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
    static func sources() -> [Source] {
        var key = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system,&key,0,nil,&bytes) == 0, bytes > 0 else { return [] }
        var ids = [UInt32](repeating: 0, count: Int(bytes)/4)
        guard AudioObjectGetPropertyData(system,&key,0,nil,&bytes,&ids) == 0 else { return [] }
        var apps = [String:Source]()
        for id in ids where read(id,kAudioProcessPropertyIsRunningOutput,UInt32(0)) != 0 {
            let pid = read(id,kAudioProcessPropertyPID,Int32(0))
            guard pid > 0, pid != getpid() else { continue }
            let app = NSRunningApplication(processIdentifier: pid)
            let bundle = string(id,kAudioProcessPropertyBundleID)
            let key = bundle.isEmpty ? (app?.bundleIdentifier ?? "pid.\(pid)") : bundle
            guard key != "com.apple.audio.coreaudiod" else { continue }
            if apps[key] == nil {
                apps[key] = Source(id:key,name:app?.localizedName ?? key,processes:[],icon:app?.icon)
            }
            apps[key]?.processes.append(id)
        }
        return apps.values.sorted { $0.name < $1.name }
    }
}

struct RouteError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class Route {
    private var tap: AudioObjectID = 0
    private var aggregate: AudioObjectID = 0
    private var token: AudioDeviceIOProcID?
    let engine: Space
    let ids: [AudioObjectID]
    let start = Date()
    init(_ source: Source, device: AudioObjectID, rate: Double, mix: Mix, silent: Bool) throws {
        ids = source.processes
        engine = Space(rate: rate, mix: mix, silent: silent)
        func check(_ code: OSStatus, _ label: String) throws {
            if code != 0 { throw RouteError(message: "\(label) failed (\(code)). Check System Audio Recording access.") }
        }
        let uid = Hardware.string(device,kAudioDevicePropertyDeviceUID)
        guard !uid.isEmpty, (8000...384000).contains(rate) else { throw RouteError(message:"Select a stereo output in macOS.") }
        let desc = CATapDescription(stereoMixdownOfProcesses: ids)
        desc.name = "Arcveil · " + source.name
        desc.isPrivate = true
        desc.muteBehavior = .mutedWhenTapped
        do {
            try check(AudioHardwareCreateProcessTap(desc,&tap),"Capture")
            let config: [String:Any] = [
                kAudioAggregateDeviceNameKey:desc.name, kAudioAggregateDeviceUIDKey:UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey:true, kAudioAggregateDeviceIsStackedKey:false,
                kAudioAggregateDeviceMainSubDeviceKey:uid,
                kAudioAggregateDeviceSubDeviceListKey:[[kAudioSubDeviceUIDKey:uid]],
                kAudioAggregateDeviceTapAutoStartKey:true,
                kAudioAggregateDeviceTapListKey:[[kAudioSubTapUIDKey:desc.uuid.uuidString,kAudioSubTapDriftCompensationKey:true]]
            ]
            try check(AudioHardwareCreateAggregateDevice(config as CFDictionary,&aggregate),"Output")
            let dsp = engine
            try check(AudioDeviceCreateIOProcIDWithBlock(&token,aggregate,nil) { _,input,_,output,_ in
                let ins = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating:input))
                let outs = UnsafeMutableAudioBufferListPointer(output)
                guard let src = ins.last, let dest = outs.first, src.mNumberChannels == 2, dest.mNumberChannels == 2,
                      let x = src.mData, let y = dest.mData, src.mDataByteSize == dest.mDataByteSize,
                      src.mDataByteSize > 0 else {
                    dsp.incompatible.store(true,ordering:.relaxed)
                    return
                }
                dsp.render(x.assumingMemoryBound(to:Float.self), y.assumingMemoryBound(to:Float.self),Int(src.mDataByteSize)/8)
            },"Audio callback")
            try check(AudioDeviceStart(aggregate,token),"Playback")
        } catch { stop(); throw error }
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
