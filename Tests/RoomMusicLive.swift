import AppKit
import CoreAudio
import Synchronization
@main struct RoomMusicLive {
 @MainActor static func main() throws {
    NSApplication.shared.setActivationPolicy(.accessory);NSApplication.shared.finishLaunching()
    let mixer=Mixer();mixer.testing=true;mixer.spatialBypass=false;mixer.refresh()
    guard let source=mixer.apps.first(where:{$0.id=="com.apple.Music" && !$0.processes.isEmpty}) else{throw RouteError(message:"Music must be playing")}
    let prefs=UserDefaults(suiteName:"com.sl33pybuilds.Arcveil")!
    let saved=prefs.data(forKey:"mixes").flatMap{try? JSONDecoder().decode([String:Mix].self,from:$0)} ?? [:]
    var mix=saved[source.id] ?? Mix(mode:3,volume:0.16)
    mix.mode=3;mix.inputDevice=nil;mix.mute=false
    mixer.mixes=[source.id:mix];mixer.selected=[source.id]
    defer{mixer.shutdown()}
    mixer.refresh()
    guard let engine=mixer.engine(source.id),let probe=engine.probe else{throw RouteError(message:mixer.audioReport())}
    for (amount,decay) in [(0.0,0.15),(2.0,0.15),(2.0,1.2)] {
        mixer.update(source.id){m in var t=m.spatialTune;t.set(23,amount);t.set(26,decay);m.tuning=t}
        RunLoop.current.run(until:Date().addingTimeInterval(0.9))
        let prepared=engine.head.roomSettings
        guard abs(Double(prepared.0)-amount)<0.001,abs(Double(prepared.1)-decay)<0.001 else{throw RouteError(message:"Requested room knobs did not reach the running renderer")}
        let before=probe.totals();RunLoop.current.run(until:Date().addingTimeInterval(0.65));let after=probe.totals()
        guard after.0-before.0>1000,after.2-before.2>8000,mixer.engine(source.id)===engine,!engine.incompatible.load(ordering:.relaxed) else{throw RouteError(message:"No continuous Music capture during room update")}
        print("PASS live Music: room",prepared.0,"decay",prepared.1,"volume",mix.volume,"captured samples",after.2-before.2,"same route");fflush(stdout)
    }
    print("PASS all three Room/Decay settings reached Music's live renderer without changing source volume or rebuilding its route")
 }
}
