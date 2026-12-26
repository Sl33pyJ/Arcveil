import AppKit
import SwiftUI

// A transparent host lets the system material sample the desktop directly.
final class MixerWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var anchor: NSStatusBarButton?
    private var targetHeight: CGFloat = 0
    private var startHeight: CGFloat = 0
    private var resizeStart: CFTimeInterval = 0
    private var duration: CFTimeInterval = 0.38
    private var opening = false
    private var fadeFrom: CGFloat = 0
    private var link: CADisplayLink?
    private(set) var closing = false
    private var moves: Bool {
        (UserDefaults.standard.object(forKey:"animate") == nil || UserDefaults.standard.bool(forKey:"animate"))
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    private func startFrames() {
        guard link == nil else { return }
        let clock = displayLink(target:self,selector:#selector(step))
        link = clock
        clock.add(to:.main,forMode:.common)
    }
    private func stopFrames() {
        link?.invalidate()
        link = nil
    }
    @objc private func step() {
        let now = CACurrentMediaTime()
        let t = min(1,max(0,(now-resizeStart)/duration))
        // One clock moves the lower edge. The header and every control keep their
        // natural size, and a reversal starts at the currently visible height.
        let eased = opening && !closing ? 1 - exp(-6*t)*(cos(7*t)+sin(7*t))*(1-t*t) : (closing ? t*t*(3-2*t) : 1-(1-t)*(1-t)*(1-t))
        let end:CGFloat = closing ? startHeight*0.89 : targetHeight
        let height = startHeight + (end-startHeight)*eased
        alphaValue = closing ? fadeFrom*(1-eased) : fadeFrom+(1-fadeFrom)*min(1,t*2.7)
        let scale = backingScaleFactor
        place(min(budget.height,(height*scale).rounded(.up)/scale))
        if t >= 1 {
            if closing { finishDismiss() }
            else { opening = false; stopFrames(); invalidateShadow() }
        }
    }
    private var monitor: Any?
    private var local: Any?
    private var trackingMenus=0
    @objc private func menuBegan(_ note:Notification){trackingMenus+=1}
    @objc private func menuEnded(_ note:Notification){trackingMenus=max(0,trackingMenus-1)}
    private var content: NSHostingView<AnyView>?
    private let mixer: Mixer
    private let budget = PanelBudget()
    init(mixer: Mixer, showSettings:Bool = false) {
        self.mixer = mixer
        super.init(contentRect: NSRect(x:0,y:0,width:390,height:220),
                   styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        NotificationCenter.default.addObserver(self,selector:#selector(menuBegan(_:)),name:NSMenu.didBeginTrackingNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(menuEnded(_:)),name:NSMenu.didEndTrackingNotification,object:nil)
        title = "Arcveil Mixer"
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        hasShadow = true
        level = .popUpMenu
        hidesOnDeactivate = false
        appearance = NSAppearance(named:.darkAqua)
        collectionBehavior = [.transient,.moveToActiveSpace,.fullScreenAuxiliary]
        animationBehavior = .none
        let view = Panel(budget:budget,mixer:mixer,settings:showSettings,measure:{ [weak self] height in
            DispatchQueue.main.async { self?.resize(height) }
        })
        let host = NSHostingView(rootView:AnyView(view))
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
        content = host
    }
    private func resize(_ height: CGFloat) {
        guard height > 0 else { return }
        let nextHeight = min(budget.height,ceil(height))
        guard nextHeight != targetHeight else { return }
        targetHeight = nextHeight
        guard !closing else { return }
        startHeight = frame.height
        fadeFrom = alphaValue
        duration = 0.19
        if isVisible && moves && !closing {
            resizeStart = CACurrentMediaTime()
            startFrames()
        } else {
            resizeStart = 0
            place(targetHeight)
        }
    }
    private func place(_ height: CGFloat) {
        guard let button = anchor, let bar = button.window, let screen = bar.screen ?? NSScreen.main else { return }
        let rect = bar.convertToScreen(button.convert(button.bounds,to:nil))
        let area = screen.visibleFrame
        // AppKit can leave the status item off screen during the first layout pass.
        let top = (rect.minY >= area.minY + targetHeight + 5 ? min(area.maxY,rect.minY) : area.maxY)-5
        let x = min(max(area.minX+6,round(rect.midX-195)),area.maxX-396)
        let next = NSRect(x:x,y:top-height,width:390,height:height)
        if frame != next { setFrame(next,display:false) }
    }
    func present(_ button: NSStatusBarButton, home:Bool = false) {
        if home { budget.homeGeneration += 1; content?.layoutSubtreeIfNeeded() }
        anchor = button
        if let screen = button.window?.screen {
            budget.height = screen.visibleFrame.height - 14
        }
        mixer.showMeters(true)
        let reversing = closing
        closing = false
        ignoresMouseEvents = false
        stopFrames()
        resizeStart = 0
        targetHeight = min(budget.height,ceil(content?.fittingSize.height ?? 220))
        opening = moves
        startHeight = reversing ? frame.height : targetHeight*0.89
        fadeFrom = reversing ? alphaValue : 0
        alphaValue = moves ? fadeFrom:1
        place(moves ? startHeight : targetHeight)
        content?.layoutSubtreeIfNeeded()
        makeKeyAndOrderFront(nil)
        button.highlight(true)
        if moves {
            duration = reversing ? 0.19 : 0.275
            resizeStart = CACurrentMediaTime()
            startFrames()
        }
        for delay in [0.08,0.3] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
                guard let self, self.isVisible else { return }
                if self.link == nil { self.place(self.targetHeight) }
            }
        }
        if monitor == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.otherMouseDown]) { [weak self] _ in self?.dismiss() }
            local = NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.keyDown]) { [weak self] event in
                guard let self else { return event }
                if self.trackingMenus>0 || event.window?.sheetParent === self || event.window?.parent === self || (NSApp.modalWindow != nil && event.window === NSApp.modalWindow) {return event}
                if event.type == .keyDown && event.keyCode == 53 { self.dismiss(); return nil }
                if event.type != .keyDown && event.window !== self && event.window !== button.window { self.dismiss() }
                return event
            }
        }
    }
    private func finishDismiss() {
        stopFrames()
        orderOut(nil)
        closing = false
        alphaValue = 1
        mixer.showMeters(false)
    }
    func dismiss(immediate:Bool = false) {
        SurroundTest.shared.stop()
        anchor?.highlight(false)
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        if let local { NSEvent.removeMonitor(local); self.local = nil }
        guard !immediate && moves && isVisible else { finishDismiss(); return }
        guard !closing else { return }
        closing = true
        ignoresMouseEvents = true
        fadeFrom = alphaValue
        startHeight = frame.height
        duration = 0.165
        resizeStart = CACurrentMediaTime()
        startFrames()
    }
    override func cancelOperation(_ sender: Any?) { dismiss() }
}
