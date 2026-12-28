import AppKit
import CoreAudio
import Synchronization

@main struct MusicCaptureLive {
 @MainActor static func main() throws {
    NSApplication.shared.setActivationPolicy(.accessory);NSApplication.shared.finishLaunching()
    let mixer=Mixer();mixer.testing=true;mixer.spatialBypass=false
    mixer.refresh()
    guard let source=mixer.apps.first(where:{$0.id=="com.apple.Music" && !$0.processes.isEmpty}) else{throw RouteError(message:"Music must be playing for the live test")}
    let prefs=UserDefaults(suiteName:"com.sl33pybuilds.Arcveil")!
    let saved=prefs.data(forKey:"mixes").flatMap{try? JSONDecoder().decode([String:Mix].self,from:$0)} ?? [:]
    var mix=saved[source.id] ?? Mix(mode:2,volume:0.16)
    mix.mode=2;mix.mute=false;mix.inputDevice="BlackHole16ch_UID";mix.stereoFallback=true
    mixer.mixes=[source.id:mix];mixer.selected=[source.id]
    defer{mixer.shutdown()}
    mixer.refresh()
    guard let engine=mixer.engine(source.id),let probe=engine.probe,engine.head.ready else{throw RouteError(message:"No ready stereo route: "+mixer.audioReport())}
    guard !mixer.capturing71(source.id),mixer.captureMix(source).inputDevice==nil else{throw RouteError(message:"Expected live stereo fallback from unused 7.1 input")}
    print("LIVE source",source.name,"volume",mix.volume,"Stereo fallback",mixer.channelStatus(source.id));fflush(stdout)
    let gain=Double((mix.packed(silent:false)>>4)&4095)/1000
    var studioChanged=false
    for mode in [0,2,0,2] {
        mixer.update(source.id){$0.mode=mode}
        RunLoop.current.run(until:Date().addingTimeInterval(0.9))
        let before=probe.totals()
        RunLoop.current.run(until:Date().addingTimeInterval(1.0))
        let after=probe.totals(),energy=Double(after.0-before.0),delta=Double(after.1-before.1),samples=after.2-before.2
        let residual=sqrt(delta/max(1,energy))
        guard energy>1000,samples>8000,!engine.incompatible.load(ordering:.relaxed),mixer.engine(source.id)===engine else{throw RouteError(message:"Music capture silent, incompatible, or unexpectedly restarted")}
        if mode==0 {guard abs(residual-abs(1-gain))<0.002 else{throw RouteError(message:"Direct did not match the same-volume reference")}}
        else {guard abs(residual-abs(1-gain))>0.005 else{throw RouteError(message:"Studio indistinguishable from same-volume Direct")};studioChanged=true}
        print(mode==0 ? "Direct":"Studio","samples",samples,"inputEnergy",energy,"difference/input RMS",residual,"same-volume Direct reference",abs(1-gain));fflush(stdout)
    }
    guard studioChanged else{throw RouteError(message:"Studio test incomplete")}
    print("PASS live Music captured through stereo fallback; Studio changes signal at the same volume; four live mode switches keep one route")
 }
}
