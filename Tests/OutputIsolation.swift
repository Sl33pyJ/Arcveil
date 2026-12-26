import Foundation
import CoreAudio
import Synchronization
import AppKit
@main struct OutputIsolation {
 @MainActor static func main() throws {
    guard let input=Outputs.devices().first(where:{$0.uid=="BlackHole16ch_UID"}) else{throw RouteError(message:"BlackHole16 required for this live check")}
    let physical=Outputs.playback(),rate=Hardware.read(physical,kAudioDevicePropertyNominalSampleRate,0.0)
    guard rate>0 else{throw RouteError(message:"A physical output with a valid sample rate is required")}
    let channel=Atomic<Int>(-1)
    var sender:AudioDeviceIOProcID?
    var seed:UInt32=2871
    let status=AudioDeviceCreateIOProcIDWithBlock(&sender,input.id,nil){_,_,_,output,_ in
        let active=channel.load(ordering:.relaxed)
        for b in UnsafeMutableAudioBufferListPointer(output) {
            guard let p=b.mData?.assumingMemoryBound(to:Float.self) else{continue}
            let n=Int(b.mNumberChannels)
            for i in 0..<Int(b.mDataByteSize)/4/n {
                seed=1664525 &* seed &+ 1013904223
                let v=(Float(seed>>8)/Float(0xFFFFFF)-0.5)*0.04
                for c in 0..<n {p[i*n+c]=c==active ? v:0}
            }
        }
    }
    guard status==0,let sender else{throw RouteError(message:"Cannot create test sender")}
    guard AudioDeviceStart(input.id,sender)==0 else{throw RouteError(message:"Cannot start sender")}
    defer{AudioDeviceStop(input.id,sender);AudioDeviceDestroyIOProcID(input.id,sender)}
    Thread.sleep(forTimeInterval:0.25)
    var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyProcessObjectList,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),bytes:UInt32=0
    AudioObjectGetPropertyDataSize(Hardware.system,&key,0,nil,&bytes)
    var all=[UInt32](repeating:0,count:Int(bytes)/4);AudioObjectGetPropertyData(Hardware.system,&key,0,nil,&bytes,&all)
    let processes=all.filter{Hardware.read($0,kAudioProcessPropertyPID,Int32(0))==getpid()}
    guard !processes.isEmpty else{throw RouteError(message:"Test process is not visible to Core Audio")}
    let a=Source(id:"test.route.a",name:"Source A",processes:processes,icon:nil),b=Source(id:"test.route.b",name:"Source B",processes:processes,icon:nil)
    guard let other=Outputs.devices().first(where:{$0.uid=="BlackHole2ch_UID"}) else{throw RouteError(message:"BlackHole2 isolated output required")}
    let speaker=PlaybackDevice(id:physical,name:"Test speaker",uid:"test-speaker",channels:2,volume:1,elements:[])
    let headphones=PlaybackDevice(id:other.id,name:"Test external",uid:"test-external",channels:2,volume:1,elements:[])
    guard Hardware.usesOutput(a,uid:input.uid),!Hardware.usesOutput(a,uid:Hardware.string(physical,kAudioDevicePropertyDeviceUID)) else{throw RouteError(message:"Input readiness must distinguish the actual source output")}
    let mixer=Mixer();mixer.testing=true;mixer.discover={[a,b]};mixer.outputInventory={[speaker,headphones]}
    mixer.selected=[a.id,b.id]
    mixer.mixes=[a.id:Mix(mode:2,volume:0.05,inputDevice:input.uid,outputDevice:speaker.uid),b.id:Mix(mode:2,volume:0.05,inputDevice:input.uid,outputDevice:headphones.uid)]
    mixer.refresh();defer{mixer.shutdown()}
    guard let originalA=mixer.engine(a.id),let originalB=mixer.engine(b.id) else{throw RouteError(message:"Initial per-source routing failed")}
    channel.store(4,ordering:.relaxed);Thread.sleep(forTimeInterval:0.5)
    guard originalA.blocks.load(ordering:.relaxed)>0,originalB.blocks.load(ordering:.relaxed)>0 else{throw RouteError(message:"Both outputs need live callbacks")}
    mixer.update(a.id){$0.outputDevice=headphones.uid}
    guard mixer.engine(a.id) !== originalA,mixer.engine(b.id) === originalB else{throw RouteError(message:"Changing one output rebuilt the other")}
    mixer.outputInventory={[speaker]};mixer.refresh()
    guard mixer.selected==[a.id,b.id],mixer.engine(a.id)==nil,mixer.engine(b.id)==nil else{throw RouteError(message:"Output disappearance lost pin or retained a stale route")}
    mixer.outputInventory={[speaker,headphones]};mixer.refresh()
    guard mixer.selected==[a.id,b.id],mixer.engine(a.id) != nil,mixer.engine(b.id) != nil else{throw RouteError(message:"Output return did not reconnect")}
    print("PASS independent per-source destinations, live switch isolation, output disappearance retention and automatic reconnect")
 }
}
