import AppKit
import SwiftUI

@main
struct WindowCheck {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        guard let button = item.button else { fatalError("Missing menu bar item") }
        button.title = "AV"
        let mixer = Mixer()
        mixer.preview = true
        mixer.output = "MacBook Pro Speakers"
        mixer.apps = ["Safari","IINA"].map {
            Source(id:$0,name:$0,processes:[],icon:nil)
        }
        mixer.mixes = [:]
        mixer.defaults = Mix(mode:2, volume:0.65)
        mixer.toggle("Safari")
        mixer.defaults = Mix(mode:3, volume:0.35)
        mixer.toggle("IINA")
        precondition(mixer.mix("Safari") == Mix(mode:2,volume:0.65))
        precondition(mixer.mix("IINA") == Mix(mode:3,volume:0.35))
        var trail = LevelTrail()
        trail.push(0.5)
        precondition(!trail.silent)
        for _ in 0..<5 { trail.push(0) }
        precondition(trail.silent)
        let meter = StatusMeter()
        meter.button = button
        meter.configure(mixer)
        let resting = button.image
        precondition(resting != nil)
        meter.display(0.65)
        precondition(button.image !== resting && button.image?.size.width == (UserDefaults.standard.bool(forKey:"barMeter") ? 18:28))
        let moving = button.image
        meter.display(0.2)
        precondition(button.image !== moving)
        for _ in 0..<5 { meter.display(0) }
        precondition(button.image?.accessibilityDescription == resting?.accessibilityDescription)
        var signal = StrandSignal()
        func render(_ strand:Strand, _ colors:[NSColor] = [.systemTeal,.systemPurple]) -> Data {
            StatusMeter.strands(strand,colors:colors,glow:true).tiffRepresentation!
        }
        let idle = render(signal.frame(0))
        precondition(idle == render(Strand(),[.red,.green]))
        signal.sample(0.75,attack:0.75,at:0)
        let samples = [0.04,0.12,0.24,0.36].map { render(signal.frame($0)) }
        precondition(Set(samples).count == samples.count)
        precondition(signal.frame(0.1).light(0.04) > signal.frame(0.1).light(0.8))
        signal.sample(0.04,attack:0.04,at:0.2)
        let overlap = signal.frame(0.3)
        precondition(overlap.light(0.345) > overlap.light(0.035) && overlap.light(0.035) > 0)
        precondition(render(signal.frame(1.2)) == idle)
        var quiet = StrandSignal()
        quiet.sample(0.05,attack:0,at:0)
        precondition(quiet.frame(0.1).power < signal.frame(0.22).power)
        precondition(signal.frame(0.1).illumination > quiet.frame(0.1).illumination)
        precondition(signal.frame(0.1).light(0.04) > signal.frame(0.1).light(0.35))
        precondition(Ink.parse("#22aAff") == 0x22aaff && Ink.parse("XX0000") == nil)
        var edited = Ink(.gruv)
        for (i,key) in Part.allCases.enumerated() { edited.overrides[key] = i*12000 }
        precondition(Ink(.gruv,edited.code).overrides == edited.overrides)
        precondition(render(Strand(),edited.strands) != idle)
        var destination:Bool?
        let shortcuts = QuickMenu(mixer) { destination = $0 }
        let menu = shortcuts.make()
        menu.performActionForItem(at:1)
        precondition(destination == true)
        menu.performActionForItem(at:0)
        precondition(destination == false)
        menu.performActionForItem(at:3)
        precondition(mixer.paused)
        shortcuts.make().performActionForItem(at:3)
        precondition(!mixer.paused)
        mixer.toggleSolo("Safari")
        let soloMenu = shortcuts.make()
        soloMenu.performActionForItem(at:soloMenu.indexOfItem(withTitle:"Clear Solo"))
        precondition(mixer.solo == nil)
        for settings in [false,true] {
            let window = MixerWindow(mixer:mixer,showSettings:settings)
            window.present(button)
            let moves = (UserDefaults.standard.object(forKey:"animate") == nil || UserDefaults.standard.bool(forKey:"animate"))
                && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let until = Date().addingTimeInterval(0.49)
            var opacity = Set<Int>()
            var openingHeights = Set<CGFloat>()
            while Date() < until {
                RunLoop.main.run(until:Date().addingTimeInterval(0.005))
                openingHeights.insert(window.frame.height)
                opacity.insert(Int(window.alphaValue*1000))
            }
            print("Height steps",openingHeights.count,"Opening steps",opacity.count, "final opacity",window.alphaValue)
            precondition(window.alphaValue == 1 && (moves ? opacity.count > 2 : opacity.count == 1))
            precondition(!moves || openingHeights.count > 4)
            let size = window.contentView!.fittingSize
            print(settings ? "Settings" : "Mixer", window.frame, "content", size)
            precondition(window.isVisible && window.frame.width == 390 && window.frame.height >= 240)
            precondition(window.frame.height >= size.height && window.frame.width >= size.width)
            precondition(window.screen?.visibleFrame.contains(window.frame) == true)
            if !settings {
                let top = window.frame.maxY
                let before = window.frame.height
                let sources = mixer.apps
                mixer.apps = []
                let end = Date().addingTimeInterval(0.45)
                var heights = Set<CGFloat>()
                while Date() < end {
                    RunLoop.main.run(until:Date().addingTimeInterval(0.006))
                    heights.insert(window.frame.height)
                    precondition(abs(window.frame.maxY-top)<1)
                }
                print("Resize steps",heights.count,"final height",window.frame.height)
                precondition(window.frame.height < before && (!moves || heights.count > 2))
                mixer.apps = sources
                RunLoop.main.run(until:Date().addingTimeInterval(0.36))
            }
            window.dismiss()
            RunLoop.main.run(until:Date().addingTimeInterval(0.07))
            if moves { precondition(window.frame.height < size.height && window.frame.height > 18) }
            window.present(button)
            RunLoop.main.run(until:Date().addingTimeInterval(0.36))
            precondition(window.isVisible && window.alphaValue == 1 && !window.ignoresMouseEvents)
            window.dismiss()
            RunLoop.main.run(until:Date().addingTimeInterval(0.4))
            precondition(!window.isVisible)
        }
        NSStatusBar.system.removeStatusItem(item)
    }
}
