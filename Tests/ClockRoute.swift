import Foundation
import CoreAudio
import Synchronization
@main struct ClockRoute {
 static func main() throws {
    guard let input=Outputs.devices().first(where:{$0.uid=="BlackHole16ch_UID"}) else{throw RouteError(message:"BlackHole16 required for this live check")}
    guard let destination=Outputs.devices().first(where:{$0.uid=="BlackHole2ch_UID"}) else{throw RouteError(message:"BlackHole2 test output required")}
    let physical=destination.id
    let original=Hardware.read(physical,kAudioDevicePropertyNominalSampleRate,0.0)
    var property=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyNominalSampleRate,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),rate:Double=44100
    guard AudioObjectSetPropertyData(physical,&property,0,nil,8,&rate)==0 else{throw RouteError(message:"Cannot set isolated output rate")}
    defer{var restore=original;AudioObjectSetPropertyData(physical,&property,0,nil,8,&restore)}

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
    let source=Source(id:"test71",name:"7.1 routing check",processes:processes,icon:nil)
    let route=try Route(source,device:physical,rate:rate,mix:Mix(mode:2,volume:0.12,inputDevice:input.uid),silent:false,testing:true)
    defer{route.stop()}
    guard route.inputChannels==16,let probe=route.engine.multichannelProbe else{throw RouteError(message:"Tap did not preserve the source stream")}
    var balance=[Double]()
    for c in 0..<8 {
        channel.store(c,ordering:.relaxed)
        Thread.sleep(forTimeInterval:0.4)
        let before=probe.totals()
        Thread.sleep(forTimeInterval:0.35)
        let after=probe.totals(),delta=zip(after,before).map(-)
        guard delta[c]>1000,(0..<8).allSatisfy({$0==c || delta[$0]==0}),delta[8]>0,delta[9]>0 else{throw RouteError(message:"Channel isolation failed for channel \(c): \(delta)")}
        balance.append(Double(delta[8])/Double(delta[9]))
        print("channel",c,"isolated input",delta[c],"ear energy",delta[8],delta[9])
    }
    for (l,r) in [(0,1),(4,5),(6,7)] {guard balance[l]>balance[r] else{throw RouteError(message:"Left/right ear cues reversed")}}
    guard abs(balance[0]-balance[4])>0.01 else{throw RouteError(message:"Front and rear response indistinguishable")}
    print("PASS 48 kHz input to 44.1 kHz output through the Core Audio aggregate, all eight isolated channels to",Hardware.string(physical,kAudioObjectPropertyName))
 }
}
