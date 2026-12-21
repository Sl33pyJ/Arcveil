import CoreAudio
import AppKit
import SwiftUI

@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let mixer = Mixer()
    let pop = NSPopover()
    var item: NSStatusItem!
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"waveform.path",accessibilityDescription:"Arcveil")
        item.button?.toolTip = "Arcveil"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        pop.behavior = .transient
        pop.delegate = self
        pop.appearance = NSAppearance(named:.darkAqua)
        let controller = NSHostingController(rootView:Panel(mixer:mixer))
        controller.sizingOptions = [.preferredContentSize]
        pop.contentViewController = controller
        mixer.start()
        if !UserDefaults.standard.bool(forKey:"welcomed") {
            UserDefaults.standard.set(true,forKey:"welcomed")
            toggle()
        }
    }
    @objc func toggle() {
        guard let button = item.button else { return }
        if pop.isShown { pop.performClose(nil); return }
        mixer.refresh()
        mixer.showMeters(true)
        pop.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
    }
    func popoverDidClose(_ notification:Notification) { mixer.showMeters(false) }
    func applicationWillTerminate(_ notification:Notification) { mixer.shutdown() }
}

try MainActor.assumeIsolated {
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Delegate()
app.delegate = delegate
if CommandLine.arguments.contains("--live-check") {
    do { try liveCheck() }
    catch { print(error.localizedDescription); exit(1) }
} else if CommandLine.arguments.contains("--preview") {
    let mixer = delegate.mixer
    mixer.preview = true
    mixer.output = "FiiO BTR7"
    mixer.apps = [Source(id:"game",name:"Overwatch",processes:[],icon:NSImage(systemSymbolName:"gamecontroller.fill",accessibilityDescription:nil)),
                  Source(id:"music",name:"Music",processes:[],icon:NSImage(systemSymbolName:"music.note",accessibilityDescription:nil))]
    mixer.selected = ["music","game"]
    mixer.mixes = ["game":Mix(mode:1,volume:0.87),"music":Mix(mode:2,volume:0.36)]
    mixer.levels = ["game":0.76,"music":0.31]
    let panel = Panel(mixer:mixer,expanded:"music",settings:CommandLine.arguments.contains("--settings")).environment(\.colorScheme,.dark).background(Color.black).clipShape(RoundedRectangle(cornerRadius:22))
    let renderer = ImageRenderer(content:panel)
    renderer.scale = 2
    if let image = renderer.cgImage {
        try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:ProcessInfo.processInfo.environment["ARC_PREVIEW"] ?? "Art/Preview.png"))
    }
} else if CommandLine.arguments.contains("--probe") {
    print("Default output:",Hardware.string(Hardware.device,kAudioObjectPropertyName))
    print("Active sources:",Hardware.sources().map { [$0.name,$0.id] })
} else { app.run() }

}
