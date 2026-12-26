import Foundation
import CoreAudio

struct PlaybackDevice:Identifiable,Equatable {
    let id:UInt32,name:String,uid:String,channels:Int,volume:Double,elements:[UInt32]
    var transport:UInt32=0
    var virtual:Bool { transport==kAudioDeviceTransportTypeAggregate || transport==kAudioDeviceTransportTypeVirtual || name.hasPrefix("CADefaultDevice") || uid.contains("BlackHole") || name.hasPrefix("Arcveil") || uid.hasPrefix("SteamStreaming") || uid=="MSLoopbackDriverDevice_UID" || uid.hasPrefix("~:") }
}
enum Outputs {
    static func devices()->[PlaybackDevice] {
        var a=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDevices,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),bytes:UInt32=0
        guard AudioObjectGetPropertyDataSize(Hardware.system,&a,0,nil,&bytes)==0 else{return []}
        var ids=[UInt32](repeating:0,count:Int(bytes)/4)
        guard AudioObjectGetPropertyData(Hardware.system,&a,0,nil,&bytes,&ids)==0 else{return []}
        return ids.compactMap { id in
            let name=Hardware.string(id,kAudioObjectPropertyName)
            guard !name.hasPrefix("Arcveil") else{return nil}
            var key=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyStreamConfiguration,mScope:kAudioDevicePropertyScopeOutput,mElement:0),size:UInt32=0
            guard AudioObjectGetPropertyDataSize(id,&key,0,nil,&size)==0,size>0 else{return nil}
            let memory=UnsafeMutableRawPointer.allocate(byteCount:Int(size),alignment:MemoryLayout<AudioBufferList>.alignment);defer{memory.deallocate()}
            guard AudioObjectGetPropertyData(id,&key,0,nil,&size,memory)==0 else{return nil}
            let channels=UnsafeMutableAudioBufferListPointer(memory.assumingMemoryBound(to:AudioBufferList.self)).reduce(0){$0+Int($1.mNumberChannels)}
            guard channels>0 else{return nil}
            var elements=[UInt32](),levels=[Float]()
            for e in 0...channels {
                var p=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyVolumeScalar,mScope:kAudioDevicePropertyScopeOutput,mElement:UInt32(e)),settable:DarwinBoolean=false,n=UInt32(4),v:Float=0
                if AudioObjectIsPropertySettable(id,&p,&settable)==0,settable.boolValue,AudioObjectGetPropertyData(id,&p,0,nil,&n,&v)==0 {
                    elements.append(UInt32(e));levels.append(v);if e==0{break}
                }
            }
            return PlaybackDevice(id:id,name:name,uid:Hardware.string(id,kAudioDevicePropertyDeviceUID),channels:channels,volume:levels.isEmpty ? 0:Double(levels.reduce(0,+)/Float(levels.count)),elements:elements,transport:Hardware.read(id,kAudioDevicePropertyTransportType,UInt32(0)))
        }.sorted{$0.name<$1.name}
    }
    static func configure71(_ d:PlaybackDevice)->Bool {
        guard d.virtual,d.channels>=8 else{return false}
        var key=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyPreferredChannelLayout,mScope:kAudioDevicePropertyScopeOutput,mElement:0),size:UInt32=0
        guard AudioObjectGetPropertyDataSize(d.id,&key,0,nil,&size)==0,size>=12+UInt32(d.channels*MemoryLayout<AudioChannelDescription>.size) else{return false}
        let memory=UnsafeMutableRawPointer.allocate(byteCount:Int(size),alignment:MemoryLayout<AudioChannelLayout>.alignment);defer{memory.deallocate()}
        guard AudioObjectGetPropertyData(d.id,&key,0,nil,&size,memory)==0 else{return false}
        let store="original71Layout."+d.uid
        if UserDefaults.standard.data(forKey:store)==nil {UserDefaults.standard.set(Data(bytes:memory,count:Int(size)),forKey:store)}
        let header=memory.assumingMemoryBound(to:AudioChannelLayout.self)
        header.pointee.mChannelLayoutTag=kAudioChannelLayoutTag_UseChannelDescriptions
        header.pointee.mNumberChannelDescriptions=UInt32(d.channels)
        let descriptions=memory.advanced(by:12).assumingMemoryBound(to:AudioChannelDescription.self)
        // Wine maps Surround to rear and SurroundDirect to side. Extra channels are unused.
        let labels:[UInt32]=[1,2,3,4,5,6,10,11]
        for c in 0..<d.channels {descriptions[c]=AudioChannelDescription();descriptions[c].mChannelLabel=c<8 ? labels[c]:0}
        return AudioObjectSetPropertyData(d.id,&key,0,nil,size,memory)==0
    }
    static func restoreLayout(_ d:PlaybackDevice)->Bool {
        let store="original71Layout."+d.uid
        guard let data=UserDefaults.standard.data(forKey:store) else{return true}
        var key=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyPreferredChannelLayout,mScope:kAudioDevicePropertyScopeOutput,mElement:0)
        let ok=data.withUnsafeBytes {AudioObjectSetPropertyData(d.id,&key,0,nil,UInt32(data.count),$0.baseAddress!)==0}
        if ok{UserDefaults.standard.removeObject(forKey:store)}
        return ok
    }
    static func playback(_ devices:[PlaybackDevice]?=nil)->UInt32 {
        let devices=devices ?? self.devices(),uid=UserDefaults.standard.string(forKey:"playbackOutputUID") ?? ""
        return devices.first{$0.uid==uid && !$0.virtual}?.id ?? devices.first{$0.id==Hardware.device && !$0.virtual}?.id ?? devices.first{!$0.virtual}?.id ?? Hardware.device
    }
    static func isSurroundInput(_ d:PlaybackDevice)->Bool {d.virtual && d.channels>=8 && d.transport != kAudioDeviceTransportTypeAggregate}
    static func useSystemInput(_ d:PlaybackDevice)->Bool {
        guard d.virtual,d.channels>=8 else{return false}
        let before=Hardware.string(Hardware.device,kAudioDevicePropertyDeviceUID)
        let physical=Hardware.string(playback(),kAudioDevicePropertyDeviceUID)
        var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),id=d.id
        guard AudioObjectSetPropertyData(Hardware.system,&key,0,nil,4,&id)==0 else{return false}
        UserDefaults.standard.set(physical,forKey:"playbackOutputUID")
        if before != d.uid && UserDefaults.standard.string(forKey:"systemOutputBefore71")==nil {UserDefaults.standard.set(before,forKey:"systemOutputBefore71")}
        return true
    }
    @discardableResult static func restoreSystemOutput(force:Bool=false)->Bool {
        let previous=UserDefaults.standard.string(forKey:"systemOutputBefore71")
        guard force || previous != nil else{return true}
        let devices=self.devices()
        guard devices.contains(where:{$0.id==Hardware.device && $0.virtual}) else {UserDefaults.standard.removeObject(forKey:"systemOutputBefore71");return true}
        var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),id=playback(devices)
        let ok=AudioObjectSetPropertyData(Hardware.system,&key,0,nil,4,&id)==0
        if ok{UserDefaults.standard.removeObject(forKey:"systemOutputBefore71")}
        return ok
    }
    static func choose(_ d:PlaybackDevice)->Bool {
        guard !d.virtual else{return false}
        // Keep a multichannel system endpoint intact while switching the binaural destination.
        if !devices().contains(where:{$0.id==Hardware.device && isSurroundInput($0)}) {
            var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),id=d.id
            guard AudioObjectSetPropertyData(Hardware.system,&key,0,nil,4,&id)==0 else{return false}
        }
        UserDefaults.standard.set(d.uid,forKey:"playbackOutputUID");return true
    }
    static func level(_ d:PlaybackDevice,_ value:Double)->Bool {
        guard value.isFinite,!d.elements.isEmpty else{return false}
        var ok=true
        for e in d.elements {
            var key=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyVolumeScalar,mScope:kAudioDevicePropertyScopeOutput,mElement:e),v=Float(max(0,min(1,value)))
            if AudioObjectSetPropertyData(d.id,&key,0,nil,4,&v) != 0 {ok=false}
        }
        return ok
    }
}
