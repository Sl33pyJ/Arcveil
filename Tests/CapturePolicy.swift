import Foundation
@main struct CapturePolicy {
 static func main() throws {
    var requested=Mix(mode:2,volume:0.16,inputDevice:"BlackHole16ch_UID",outputDevice:"headphones")
    let stereo=requested.capture(onSelectedInput:false)
    precondition(stereo.inputDevice==nil && stereo.mode==2 && stereo.volume==0.16 && stereo.outputDevice=="headphones")
    precondition(requested.inputDevice != nil,"Fallback must not erase the user's preferred 7.1 device")
    precondition(requested.capture(onSelectedInput:true).inputDevice==requested.inputDevice)
    requested.stereoFallback=false
    precondition(requested.capture(onSelectedInput:false).inputDevice==requested.inputDevice)
    let old=Data(#"{"mode":2,"volume":0.16,"depth":0.5,"width":1,"mute":false,"inputDevice":"BlackHole16ch_UID"}"#.utf8)
    let migrated=try JSONDecoder().decode(Mix.self,from:old)
    precondition(migrated.stereoFallback==nil && migrated.capture(onSelectedInput:false).inputDevice==nil)
    let roundtrip=try JSONDecoder().decode(Mix.self,from:JSONEncoder().encode(requested))
    precondition(roundtrip==requested)
    print("PASS old configurations migrate to safe stereo fallback, 7.1 recovery, strict opt-out, independent volume/output and persistence")
 }
}
