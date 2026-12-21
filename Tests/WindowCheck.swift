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
