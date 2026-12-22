import AppKit
import SwiftUI
@main struct Fit {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        for height:CGFloat in [360,820] {
            for n in [0,3,22] {
                let mixer = Mixer()
                mixer.preview=true
                mixer.output="Headphones"
                mixer.apps=(0..<n).map { Source(id:"source-\($0)",name:"Test \($0)",processes:[],icon:nil) }
                mixer.selected=Set(mixer.apps.map(\.id))
                let budget=PanelBudget()
                budget.height=height
                let panel=Panel(budget:budget,mixer:mixer,settings:n==0)
                let host=NSHostingView(rootView:panel)
                let size=host.fittingSize
                print(height,n,size)
                precondition(size.height <= height && size.width == 390 && size.height > 200)
                if n==22 || height==360 {precondition(size.height>height-36)}
            }
        }
    }
}
