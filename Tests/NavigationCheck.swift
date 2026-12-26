import AppKit
import SwiftUI
@main struct NavigationCheck {
 @MainActor static func main(){
    let app=NSApplication.shared;app.setActivationPolicy(.accessory);app.finishLaunching()
    let item=NSStatusBar.system.statusItem(withLength:30)
    let mixer=Mixer();mixer.preview=true
    let window=MixerWindow(mixer:mixer,showSettings:true)
    window.present(item.button!)
    RunLoop.main.run(until:Date().addingTimeInterval(0.7))
    let settingsSize=window.contentView!.fittingSize
    window.dismiss(immediate:true)
    window.present(item.button!,home:true)
    RunLoop.main.run(until:Date().addingTimeInterval(0.7))
    let returnedSize=window.contentView!.fittingSize
    window.dismiss(immediate:true)
    let home=MixerWindow(mixer:mixer)
    home.present(item.button!)
    RunLoop.main.run(until:Date().addingTimeInterval(0.7))
    let homeSize=home.contentView!.fittingSize
    print("Settings",settingsSize,"Returned",returnedSize,"Fresh home",homeSize)
    precondition(settingsSize != homeSize && returnedSize == homeSize)
    home.dismiss(immediate:true);NSStatusBar.system.removeStatusItem(item)
    print("PASS menu reopening resets Settings to the main mixer layout")
 }
}
