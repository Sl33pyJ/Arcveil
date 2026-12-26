import Foundation
import CoreAudio
@main struct IINA71 {
 static func main() throws {
    guard let source=Hardware.sources().first(where:{$0.name=="IINA" && !$0.processes.isEmpty}) else{throw RouteError(message:"Play the generated 7.1 fixture in IINA first")}
    let output=Outputs.playback(),rate=Hardware.read(output,kAudioDevicePropertyNominalSampleRate,0.0)
    let route=try Route(source,device:output,rate:rate,mix:Mix(mode:2,volume:0.12,inputDevice:"BlackHole16ch_UID"),silent:false,testing:true)
    defer{route.stop()}
    guard let probe=route.engine.multichannelProbe else{throw RouteError(message:"Missing channel probe")}
    let before=probe.totals()
    let deadline=Date().addingTimeInterval(30)
    while Date()<deadline {
        Thread.sleep(forTimeInterval:0.2)
        let values=zip(probe.totals(),before).map(-)
        if values.prefix(8).allSatisfy({$0>1000}){break}
    }
    print("extra channels",probe.extra.map{$0.value.load(ordering:.relaxed)});fflush(stdout)
    let delta=zip(probe.totals(),before).map(-)
    print("IINA captured channels",route.inputChannels,"input powers",Array(delta.prefix(8)),"ear powers",Array(delta.suffix(2)));fflush(stdout)
    guard delta.allSatisfy({$0>1000}) else{throw RouteError(message:"IINA did not deliver all eight discrete channels")}
    print("PASS live IINA eight-channel decoding through BlackHole and Arcveil to stereo headphone rendering")
 }
}
