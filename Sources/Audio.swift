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
    static func objects(_ id:UInt32,_ selector:UInt32,scope:UInt32=kAudioObjectPropertyScopeGlobal)->[UInt32]{
        var key=AudioObjectPropertyAddress(mSelector:selector,mScope:scope,mElement:0),bytes:UInt32=0
        guard AudioObjectGetPropertyDataSize(id,&key,0,nil,&bytes)==0,bytes>0 else{return []}
        var values=[UInt32](repeating:0,count:Int(bytes)/4)
        guard AudioObjectGetPropertyData(id,&key,0,nil,&bytes,&values)==0 else{return []}
        return values
    }
    static func usesOutput(_ source:Source,uid:String)->Bool {
        func matches(_ id:UInt32,_ depth:Int)->Bool {
            if string(id,kAudioDevicePropertyDeviceUID)==uid{return true}
            guard depth<3 else{return false}
            return objects(id,kAudioAggregateDevicePropertyActiveSubDeviceList).contains{matches($0,depth+1)}
        }
        return source.processes.contains {process in
            objects(process,kAudioProcessPropertyDevices,scope:kAudioDevicePropertyScopeOutput).contains{matches($0,0)}
        }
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
    private var renderer:Space?
    var engine:Space {renderer!}
    let outputDevice:UInt32
    let outputRate:Double
    let ids: [AudioObjectID]
    let inputUID:String
    let inputChannels:Int
    let sideFirst:Bool
    private(set) var start = Date()
    init(_ source: Source, device: AudioObjectID, rate: Double, mix: Mix, silent: Bool, testing: Bool = false) throws {
        guard (8000...384000).contains(rate) else { throw RouteError(message:"Select a valid stereo output.") }
        ids = source.processes;outputDevice=device;outputRate=rate
        inputUID=mix.inputDevice ?? "";sideFirst=mix.sideFirst ?? false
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
                      format.mFormatFlags & kAudioFormatFlagIsFloat != 0,format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0 else{throw RouteError(message:"The 7.1 input needs one interleaved Float32 stream with at least eight channels.")}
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
            // The aggregate performs hardware/tap clock conversion. Render at its actual rate,
            // which can differ from the physical DAC's nominal rate.
            let renderRate=Hardware.read(aggregate,kAudioDevicePropertyNominalSampleRate,rate)
            renderer=Space(rate:renderRate,mix:mix,silent:silent)
            if mix.mode>=2 && !engine.head.ready {throw RouteError(message:"Headphone renderer unavailable.")}
            if testing {engine.probe=SignalProbe();engine.multichannelProbe=MultichannelProbe()}
            let bridge=RouteBuffers(engine:engine,channels:inputChannels,sideFirst:mix.sideFirst ?? false)
            try check(AudioDeviceCreateIOProcIDWithBlock(&token,aggregate,nil) { _,input,_,output,_ in
                bridge.render(input,output)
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

// Core Audio can present stereo as one interleaved buffer or two mono buffers.
// Empty callbacks occur while devices warm up or a source waits for virtual input.
final class RouteBuffers:@unchecked Sendable {
    let engine:Space,channels:Int,sideFirst:Bool
    private let scratch=UnsafeMutablePointer<Float>.allocate(capacity:65536)
    init(engine:Space,channels:Int,sideFirst:Bool){self.engine=engine;self.channels=channels;self.sideFirst=sideFirst}
    deinit{scratch.deallocate()}
    func render(_ input:UnsafePointer<AudioBufferList>,_ output:UnsafeMutablePointer<AudioBufferList>){
        let ins=UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating:input)),outs=UnsafeMutableAudioBufferListPointer(output)
        for b in outs {if let p=b.mData{memset(p,0,Int(b.mDataByteSize))}}
        guard let source=ins.last(where:{Int($0.mNumberChannels)==channels && $0.mData != nil && $0.mDataByteSize>0}),let raw=source.mData else{return}
        let frames=Int(source.mDataByteSize)/(channels*4)
        guard frames>0 else{return}
        let interleaved=outs.first(where:{$0.mNumberChannels>=2 && $0.mData != nil && Int($0.mDataByteSize)>=frames*Int($0.mNumberChannels)*4})
        if let dest=interleaved,dest.mNumberChannels==2,let data=dest.mData {
            engine.incompatible.store(false,ordering:.relaxed)
            engine.render(raw.assumingMemoryBound(to:Float.self),data.assumingMemoryBound(to:Float.self),frames,channels:channels,sideFirst:sideFirst)
            return
        }
        let mono=outs.filter{$0.mNumberChannels==1 && $0.mData != nil && Int($0.mDataByteSize)>=frames*4}
        guard frames<=32768,interleaved != nil || !mono.isEmpty else{engine.incompatible.store(true,ordering:.relaxed);return}
        engine.incompatible.store(false,ordering:.relaxed)
        engine.render(raw.assumingMemoryBound(to:Float.self),scratch,frames,channels:channels,sideFirst:sideFirst)
        if let dest=interleaved,let data=dest.mData?.assumingMemoryBound(to:Float.self){
            let stride=Int(dest.mNumberChannels)
            for i in 0..<frames{data[i*stride]=scratch[i*2];data[i*stride+1]=scratch[i*2+1]}
        }else if mono.count>=2 {
            let left=mono[0].mData!.assumingMemoryBound(to:Float.self),right=mono[1].mData!.assumingMemoryBound(to:Float.self)
            for i in 0..<frames{left[i]=scratch[i*2];right[i]=scratch[i*2+1]}
        }else if let data=mono[0].mData?.assumingMemoryBound(to:Float.self){
            for i in 0..<frames{data[i]=(scratch[i*2]+scratch[i*2+1])*0.5}
        }
    }
}
