import CoreAudio
import AppKit
import SwiftUI

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    let mixer = Mixer()
    lazy var panel = MixerWindow(mixer:mixer)
    var item: NSStatusItem!
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength:36)
        meter.button = item.button
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        mixer.onRefresh = { [weak self] in self?.updateIcon() }
        updateIcon()
        NotificationCenter.default.addObserver(self,selector:#selector(updateIcon),name:UserDefaults.didChangeNotification,object:nil)
        if item.button?.image == nil { item.button?.image = NSImage(systemSymbolName:"waveform",accessibilityDescription:"Arcveil") }
        item.button?.toolTip = "Arcveil"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        ReleaseCheck.shared.start()
        mixer.start()
        if !UserDefaults.standard.bool(forKey:"welcomed") || CommandLine.arguments.contains("--show") {
            UserDefaults.standard.set(true,forKey:"welcomed")
            toggle()
        }
    }
    let meter = StatusMeter()
    lazy var shortcuts = QuickMenu(mixer) { [weak self] settings in
        DispatchQueue.main.async {
            guard let self, let button = self.item.button else { return }
            self.panel.dismiss(immediate:true)
            self.panel = MixerWindow(mixer:self.mixer,showSettings:settings)
            self.panel.present(button)
        }
    }
    @objc func updateIcon() { meter.configure(mixer) }
    @objc func toggle() {
        guard let button = item.button else { return }
        if let event = NSApp.currentEvent, event.type == .rightMouseUp ||
            (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            panel.dismiss(immediate:true)
            shortcuts.make().popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.maxY+3),in:button)
            return
        }
        if panel.isVisible && !panel.closing { panel.dismiss() } else { panel.present(button,home:true) }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isVisible { toggle() }
        return true
    }
    func applicationWillTerminate(_ notification:Notification) { mixer.shutdown();Outputs.restoreSystemOutput() }
}

try MainActor.assumeIsolated {
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if let url = Bundle.main.url(forResource:"Arcveil",withExtension:"icns"),
   let mark = NSImage(contentsOf:url) {
    app.applicationIconImage = mark
}
let delegate = Delegate()
app.delegate = delegate
if CommandLine.arguments.contains("--live-check") {
    do { try liveCheck() }
    catch { print(error.localizedDescription); exit(1) }
} else if CommandLine.arguments.contains("--preview") {
    let mixer = delegate.mixer
    mixer.preview = true
    mixer.output = "FiiO BTR7"
    mixer.apps = [Source(id:"browser",name:"Safari",processes:[],icon:NSImage(systemSymbolName:"safari.fill",accessibilityDescription:nil)),
                  Source(id:"music",name:"Music",processes:[],icon:NSImage(systemSymbolName:"music.note",accessibilityDescription:nil))]
    mixer.selected = ["music","browser"]
    mixer.mixes = ["browser":Mix(mode:1,volume:0.87),"music":Mix(mode:2,volume:0.36)]
    mixer.levels = ["browser":0.76,"music":0.31]
    MediaModel.shared.current = Playing(id:"music",name:"Music",title:"Evening Signals",artist:"Arcveil demo",playing:true)
    let panel = Panel(mixer:mixer,expanded:"music",settings:CommandLine.arguments.contains("--settings"),inputs:CommandLine.arguments.contains("--microphones"),page:CommandLine.arguments.contains("--audio") ? 1:CommandLine.arguments.contains("--general") ? 3:CommandLine.arguments.contains("--menu") ? 2:0).environment(\.colorScheme,.dark).background(LinearGradient(colors:[Color(white:0.36),Color(white:0.12)],startPoint:.topLeading,endPoint:.bottomTrailing)).clipShape(RoundedRectangle(cornerRadius:22))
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
