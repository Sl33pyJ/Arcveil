import AppKit
import CoreAudio
import Synchronization

struct Source: Identifiable {
    let id: String
    let name: String
    var processes: [AudioObjectID]
    let icon: NSImage?
}

enum Hardware {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static func read<T>(_ id: AudioObjectID, _ key: UInt32, _ fallback: T) -> T {
        var address = AudioObjectPropertyAddress(mSelector: key, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var size = UInt32(MemoryLayout<T>.size)
        var result = fallback
        let status = withUnsafeMutableBytes(of: &result) {
            AudioObjectGetPropertyData(id,&address,0,nil,&size,$0.baseAddress!)
        }
        return status == 0 ? result : fallback
    }
    static func string(_ id: AudioObjectID, _ key: UInt32) -> String {
        let p: Unmanaged<CFString>? = read(id,key,nil)
        return p?.takeRetainedValue() as String? ?? ""
    }
    static var device: AudioObjectID { read(system,kAudioHardwarePropertyDefaultOutputDevice,UInt32(0)) }
    static func sources(input:Bool = false) -> [Source] {
        var key = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system,&key,0,nil,&bytes) == 0, bytes > 0 else { return [] }
        var ids = [UInt32](repeating: 0, count: Int(bytes)/4)
        guard AudioObjectGetPropertyData(system,&key,0,nil,&bytes,&ids) == 0 else { return [] }
        var apps = [String:Source]()
        let parents = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        for id in ids where read(id,input ? kAudioProcessPropertyIsRunningInput:kAudioProcessPropertyIsRunningOutput,UInt32(0)) != 0 {
            let pid = read(id,kAudioProcessPropertyPID,Int32(0))
            guard pid > 0, pid != getpid() else { continue }
            let app = NSRunningApplication(processIdentifier: pid)
            let bundle = string(id,kAudioProcessPropertyBundleID)
            let name = app?.localizedName ?? ""
            let helpers = [" Graphics and Media"," Web Content"," Helper (Renderer)"," Helper (GPU)"," Helper (Plugin)"," Helper"]
            let suffix = helpers.first { name.hasSuffix($0) }
            let parentName = suffix.map { String(name.dropLast($0.count)) }
            let byID = parents.first { !bundle.isEmpty && $0.bundleIdentifier == bundle }
            let matches = parents.filter { candidate in
                guard let url = candidate.bundleURL, let helper = app?.bundleURL else { return false }
                return helper.path.hasPrefix(url.path + "/Contents/")
            }
            let byName = parents.filter { parentName != nil && $0.localizedName == parentName }
            let parent = byID ?? (matches.count == 1 ? matches.first : nil) ?? (byName.count == 1 ? byName.first : nil)
            let safari = name == "Safari Graphics and Media" || bundle == "com.apple.Safari"
            let key = safari ? "com.apple.Safari" : parent?.bundleIdentifier ?? (bundle.isEmpty ? (app?.bundleIdentifier ?? "pid.\(pid)") : bundle)
            guard key != "com.apple.audio.coreaudiod" else { continue }
            if apps[key] == nil {
                let owner = safari ? NSRunningApplication.runningApplications(withBundleIdentifier:key).first : parent ?? app
                let label = safari ? "Safari" : owner?.localizedName ?? parentName ?? key
                let icon = owner?.icon ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier:key).map { NSWorkspace.shared.icon(forFile:$0.path) }
                apps[key] = Source(id:key,name:label,processes:[],icon:icon)
            }
            apps[key]?.processes.append(id)
        }
        if !input {
            for app in parents {
                guard let id=app.bundleIdentifier,id != Bundle.main.bundleIdentifier,
                      !app.isTerminated,apps[id] == nil else { continue }
                apps[id]=Source(id:id,name:app.localizedName ?? id,processes:[],icon:app.icon)
            }
        }
        for key in apps.keys { apps[key]?.processes.sort() }
        return apps.values.sorted { $0.name < $1.name }
    }
}

struct RouteError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// Ownership moves from the setup queue to Mixer, then back for teardown.
// The real-time callback captures only Space, never the Route or its handles.
final class Route: @unchecked Sendable {
    private var tap: AudioObjectID = 0
    private var aggregate: AudioObjectID = 0
    private var token: AudioDeviceIOProcID?
    let engine: Space
    let ids: [AudioObjectID]
    let inputUID:String
    let inputChannels:Int
    let sideFirst:Bool
    private(set) var start = Date()
    init(_ source: Source, device: AudioObjectID, rate: Double, mix: Mix, silent: Bool, testing: Bool = false) throws {
        guard (8000...384000).contains(rate) else { throw RouteError(message:"Select a valid stereo output.") }
        ids = source.processes
        inputUID=mix.inputDevice ?? "";sideFirst=mix.sideFirst ?? false
        engine = Space(rate: rate, mix: mix, silent: silent)
        if mix.mode>=2 && !engine.head.ready { throw RouteError(message:"The headphone renderer could not load its bundled data.") }
        if testing { engine.probe = SignalProbe();engine.multichannelProbe=MultichannelProbe() }
        func check(_ code: OSStatus, _ label: String) throws {
            if code != 0 { throw RouteError(message: "\(label) failed (\(code)). Check System Audio Recording access.") }
        }
        let uid = Hardware.string(device,kAudioDevicePropertyDeviceUID)
        guard !uid.isEmpty, (8000...384000).contains(rate) else { throw RouteError(message:"Select a stereo output in macOS.") }
        let desc = inputUID.isEmpty ? CATapDescription(stereoMixdownOfProcesses: ids):CATapDescription(processes:ids,deviceUID:inputUID,stream:0)
        let captureUID=inputUID
        inputChannels=captureUID.isEmpty ? 2:(Outputs.devices().first{$0.uid==captureUID}?.channels ?? 0)
        guard inputUID.isEmpty || inputChannels>=8 else {throw RouteError(message:"Choose an available 8-channel or 16-channel virtual input device.")}
        desc.name = "Arcveil · " + source.name
        desc.isPrivate = true
        desc.muteBehavior = .mutedWhenTapped
        do {
            try check(AudioHardwareCreateProcessTap(desc,&tap),"Capture")
            if !inputUID.isEmpty {
                let format=Hardware.read(tap,kAudioTapPropertyFormat,AudioStreamBasicDescription())
                guard Int(format.mChannelsPerFrame)==inputChannels,format.mBitsPerChannel==32,format.mFormatID==kAudioFormatLinearPCM,
                      format.mFormatFlags & kAudioFormatFlagIsFloat != 0,format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0,
                      format.mSampleRate==rate else{throw RouteError(message:"7.1 input and playback must use the same sample rate and one interleaved Float32 stream. Set both devices to 48 kHz in Audio MIDI Setup.")}
            }
            let config: [String:Any] = [
                kAudioAggregateDeviceNameKey:desc.name, kAudioAggregateDeviceUIDKey:UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey:true, kAudioAggregateDeviceIsStackedKey:false,
                kAudioAggregateDeviceMainSubDeviceKey:uid,
                kAudioAggregateDeviceSubDeviceListKey:[[kAudioSubDeviceUIDKey:uid]],
                kAudioAggregateDeviceTapAutoStartKey:true,
                kAudioAggregateDeviceTapListKey:[[kAudioSubTapUIDKey:desc.uuid.uuidString,kAudioSubTapDriftCompensationKey:true]]
            ]
            try check(AudioHardwareCreateAggregateDevice(config as CFDictionary,&aggregate),"Output")
            let dsp = engine,channelCount=inputChannels,swap=mix.sideFirst ?? false
            try check(AudioDeviceCreateIOProcIDWithBlock(&token,aggregate,nil) { _,input,_,output,_ in
                let ins = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating:input))
                let outs = UnsafeMutableAudioBufferListPointer(output)
                guard let src = ins.last, let dest = outs.first, Int(src.mNumberChannels) == channelCount, dest.mNumberChannels == 2,
                      let x = src.mData, let y = dest.mData, src.mDataByteSize / UInt32(channelCount) == dest.mDataByteSize / 2,
                      src.mDataByteSize > 0 else {
                    dsp.incompatible.store(true,ordering:.relaxed)
                    return
                }
                dsp.render(x.assumingMemoryBound(to:Float.self), y.assumingMemoryBound(to:Float.self),Int(dest.mDataByteSize)/8,channels:channelCount,sideFirst:swap)
            },"Audio callback")
            try check(AudioDeviceStart(aggregate,token),"Playback")
            start = Date()
            lastAdvance = ProcessInfo.processInfo.systemUptime
        } catch { stop(); throw error }
    }
    private var lastBlocks = 0
    private var lastAdvance = ProcessInfo.processInfo.systemUptime
    func stalled() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        let count = engine.blocks.load(ordering:.relaxed)
        if count != lastBlocks {
            lastBlocks = count
            lastAdvance = now
        }
        return now-lastAdvance > 3
    }
    func stop() {
        if let token {
            AudioDeviceStop(aggregate,token)
            AudioDeviceDestroyIOProcID(aggregate,token)
            self.token = nil
        }
        if aggregate != 0 { AudioHardwareDestroyAggregateDevice(aggregate); aggregate = 0 }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap); tap = 0 }
    }
    deinit { stop() }
}
