import Foundation
import AppKit
import CoreAudio
@main struct RouteRetention {
 @MainActor static func main(){
    let helper=PlaybackDevice(id:999,name:"CADefaultDeviceAggregate",uid:"test-helper",channels:2,volume:1,elements:[],transport:kAudioDeviceTransportTypeAggregate)
    precondition(helper.virtual,"Internal aggregate must not appear as physical output")
    let encoded=try! JSONEncoder().encode(Mix(outputDevice:"external-device"))
    precondition((try! JSONDecoder().decode(Mix.self,from:encoded)).outputDevice=="external-device")
    let mixer=Mixer();mixer.testing=true
    let source=Source(id:"test.route.waiting",name:"Waiting source",processes:[999999],icon:nil)
    mixer.discover={ [source] }
    mixer.selected=[source.id];mixer.mixes=[source.id:Mix(inputDevice:"Missing-input-device")]
    mixer.refresh()
    precondition(mixer.selected.contains(source.id),"A failed input route must not remove the user's pin")
    mixer.discover={[]};mixer.refresh()
    precondition(mixer.selected.contains(source.id) && mixer.apps.contains{$0.id==source.id},"An unavailable app must remain pinned")
    mixer.shutdown()
    print("PASS route failure and disappearing source retain user pins")
 }
}
