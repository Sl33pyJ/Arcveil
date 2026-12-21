import AppKit
import SwiftUI

// A transparent host lets the system material sample the desktop directly.
final class MixerWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var anchor: NSStatusBarButton?
    private var targetHeight: CGFloat = 0
    private var monitor: Any?
    private var local: Any?
    private var content: NSHostingView<AnyView>?
    private let mixer: Mixer
    init(mixer: Mixer, showSettings:Bool = false) {
        self.mixer = mixer
        super.init(contentRect: NSRect(x:0,y:0,width:390,height:220),
                   styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title = "Arcveil Mixer"
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        hasShadow = true
        level = .popUpMenu
        hidesOnDeactivate = false
        appearance = NSAppearance(named:.darkAqua)
        collectionBehavior = [.transient,.moveToActiveSpace,.fullScreenAuxiliary]
        let view = Panel(mixer:mixer,settings:showSettings)
            .fixedSize(horizontal:true,vertical:true)
            .onGeometryChange(for:CGFloat.self) { $0.size.height } action: { [weak self] height in
                DispatchQueue.main.async { self?.resize(height) }
            }
        let host = NSHostingView(rootView:AnyView(view))
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
        content = host
    }
    private func resize(_ height: CGFloat) {
        guard height > 0 else { return }
        targetHeight = ceil(height)
        guard let button = anchor, let bar = button.window, let screen = bar.screen ?? NSScreen.main else { return }
        let rect = bar.convertToScreen(button.convert(button.bounds,to:nil))
        let area = screen.visibleFrame
        // AppKit can leave the status item off screen during the first layout pass.
        let top = (rect.minY >= area.minY + targetHeight + 5 ? min(area.maxY,rect.minY) : area.maxY)-5
        let x = min(max(area.minX+6,round(rect.midX-195)),area.maxX-396)
        let next = NSRect(x:x,y:top-targetHeight,width:390,height:targetHeight)
        if frame != next { setFrame(next,display:true); invalidateShadow() }
    }
    func present(_ button: NSStatusBarButton) {
        anchor = button
        mixer.refresh()
        mixer.showMeters(true)
        resize(content?.fittingSize.height ?? 220)
        makeKeyAndOrderFront(nil)
        button.highlight(true)
        for delay in [0.08,0.3] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
                guard let self, self.isVisible else { return }
                self.resize(self.targetHeight)
            }
        }
        if monitor == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.otherMouseDown]) { [weak self] _ in self?.dismiss() }
            local = NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.keyDown]) { [weak self] event in
                guard let self else { return event }
                if event.type == .keyDown && event.keyCode == 53 { self.dismiss(); return nil }
                if event.type != .keyDown && event.window !== self && event.window !== button.window { self.dismiss() }
                return event
            }
        }
    }
    func dismiss() {
        orderOut(nil)
        anchor?.highlight(false)
        mixer.showMeters(false)
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        if let local { NSEvent.removeMonitor(local); self.local = nil }
    }
    override func cancelOperation(_ sender: Any?) { dismiss() }
}
