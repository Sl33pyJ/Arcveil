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
        precondition(button.image !== resting && button.image?.isTemplate == true)
        let moving = button.image
        meter.display(0.2)
        precondition(button.image !== moving)
        for _ in 0..<5 { meter.display(0) }
        precondition(button.image?.accessibilityDescription == resting?.accessibilityDescription)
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
            RunLoop.main.run(until:Date().addingTimeInterval(0.35))
            let size = window.contentView!.fittingSize
            print(settings ? "Settings" : "Mixer", window.frame, "content", size)
            precondition(window.isVisible && window.frame.width == 390 && window.frame.height >= 240)
            precondition(window.frame.height >= size.height && window.frame.width >= size.width)
            precondition(window.screen?.visibleFrame.contains(window.frame) == true)
            window.dismiss()
            precondition(!window.isVisible)
        }
        NSStatusBar.system.removeStatusItem(item)
    }
}
