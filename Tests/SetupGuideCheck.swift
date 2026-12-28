import AppKit
import SwiftUI
@main struct SetupGuideCheck {
 @MainActor static func main(){
    NSApplication.shared.setActivationPolicy(.accessory);NSApplication.shared.finishLaunching()
    let mixer=Mixer();mixer.preview=true
    for step in 0..<7 {
        let host=NSHostingView(rootView:SetupGuide(mixer:mixer,visible:.constant(true),step:step).frame(width:350))
        let size=host.fittingSize
        precondition(size.width==350 && size.height.isFinite && size.height>100 && size.height<800)
        precondition(!mixer.hasRoutes && mixer.selected.isEmpty)
        print("PASS setup step",step+1,"fits",size)
    }
 }
}
