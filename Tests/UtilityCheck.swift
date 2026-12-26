import AppKit
import SwiftUI
@main struct ControlsCheck {
 @MainActor static func main() {
    let app=NSApplication.shared;app.setActivationPolicy(.accessory);app.finishLaunching()
    let prefs=UserDefaults.standard
    let original=prefs.stringArray(forKey:"hiddenSources")
    let names=prefs.dictionary(forKey:"hiddenSourceNames")
    defer {
        prefs.set(original,forKey:"hiddenSources")
        prefs.set(names,forKey:"hiddenSourceNames")
    }
    let visibility=SourceVisibility.shared
    let a=Source(id:"test.a",name:"One",processes:[],icon:nil)
    let b=Source(id:"test.b",name:"Two",processes:[],icon:nil)
    visibility.set(a,hidden:true)
    precondition(visibility.hidden.contains(a.id) && !visibility.hidden.contains(b.id))
    precondition(SourceVisibility().hidden.contains(a.id))
    visibility.set(a,hidden:false)
    precondition(!visibility.hidden.contains(a.id))
    precondition(ThemeEntry.all.count==197 && Set(ThemeEntry.all.map(\.id)).count==197)
    precondition(MonkeyPalette.all.count==187)
    for theme in MonkeyPalette.all {
        let ink=Ink(.ember,theme.code)
        precondition(ink.overrides.count==Part.allCases.count)
        precondition(ink.rgb(.base)==Ink.parse(theme.bg) && ink.rgb(.text)==Ink.parse(theme.text))
    }
    print("PASS 187 Monkeytype palettes and all native color roles")
    let inputs=Microphones.inputs()
    for d in inputs {
        precondition((0...1).contains(d.volume))
        if !d.elements.isEmpty { precondition(Microphones.set(d,d.volume)) }
    }
    print("PASS visibility persistence and device gain read/write",inputs.count)
    let budget=PanelBudget();budget.height=720
    let mixer=Mixer();mixer.preview=true;mixer.apps=[a,b]
    for page in [0,1,2,3] {
        let host=NSHostingView(rootView:Panel(budget:budget,mixer:mixer,settings:true,page:page))
        let size=host.fittingSize
        precondition(size.height <= budget.height && size.width == 390)
    }
    let mic=NSHostingView(rootView:Panel(budget:budget,mixer:mixer,inputs:true))
    precondition(mic.fittingSize.height <= budget.height)
    print("PASS four settings pages and microphone panel fit")
    let prepared=Mixer();prepared.testing=true;prepared.refresh()
    if let candidate=prepared.apps.first(where:{$0.processes.isEmpty}) {
        prepared.toggle(candidate.id)
        prepared.update(candidate.id) { $0.volume=0.23 }
        precondition(prepared.selected.contains(candidate.id) && prepared.mix(candidate.id).volume==0.23)
        precondition(prepared.engine(candidate.id)==nil && prepared.warning.isEmpty)
        prepared.shutdown()
        print("PASS open app can be linked and configured before playback")
    } else { preconditionFailure("Expected an idle desktop app for pre-playback test") }

    if CommandLine.arguments.contains("--music") || CommandLine.arguments.contains("--music-controls") {
        let (playing,error)=PlayerScript.read("com.apple.Music","Music")
        print("Music",playing?.title ?? "-",playing?.playing ?? false,error)
        if CommandLine.arguments.contains("--music-controls"),let player=playing {
            precondition(PlayerScript.command(player,"playpause").isEmpty)
            var restore=player;restore.playing.toggle()
            defer { _ = PlayerScript.command(restore,"playpause") }
            let (changed,issue)=PlayerScript.read(player.id,player.name)
            precondition(issue.isEmpty && changed?.playing == !player.playing)
            print("PASS targeted Apple Music play/pause, restoring original state")
        }
    }
 }
}
