import AppKit
import SwiftUI

struct LevelTrail {
    private(set) var heights = [Int](repeating:0,count:5)
    mutating func push(_ level:Float) {
        heights.removeFirst()
        heights.append(level.isFinite && level > 0.0005 ? max(1,Int((min(1,level).squareRoot()*8).rounded())) : 0)
    }
    var silent: Bool { heights.allSatisfy { $0 == 0 } }
}

@MainActor final class StatusMeter: NSObject {
    private var display: CADisplayLink?
    private weak var source: Mixer?
    @objc private func frame() {
        guard let source else { display?.invalidate(); display = nil; return }
        tick(source)
    }
    weak var button: NSStatusBarButton?
    private var timer: Timer?
    private var trail = LevelTrail()
    private var lastSymbol = ""
    private var rate = 0
    private var helix = true
    private var pulse = true
    private var colors = [NSColor.systemCyan,NSColor.systemPurple]
    private var glow = true

    func configure(_ mixer:Mixer) {
        let prefs = UserDefaults.standard
        let enabled = prefs.bool(forKey:"liveIcon") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let previousStyle = helix
        helix = !prefs.bool(forKey:"barMeter")
        let nextPulse = helix && !prefs.bool(forKey:"fullColorIcon")
        if nextPulse != pulse { lastSymbol = ""; pulse = nextPulse }
        let palette = Palette(rawValue:prefs.string(forKey:"palette") ?? "") ?? .ember
        let nextColors = Ink(palette,prefs.bool(forKey:"useCustomInk") ? prefs.string(forKey:"customInk") ?? "" : "").strands
        let previousGlow = glow
        if nextColors != colors { lastSymbol = ""; colors = nextColors }
        glow = prefs.object(forKey:"bloom") == nil || prefs.bool(forKey:"bloom")
        if previousGlow != glow { lastSymbol = "" }
        let fps = enabled && mixer.hasRoutes && !mixer.paused ? (prefs.bool(forKey:"ecoIcon") ? 6:(helix ? 60:15)) : 0
        if fps != rate || previousStyle != helix {
            display?.invalidate()
            display = nil
            source = mixer
            timer?.invalidate()
            timer = nil
            rate = fps
            trail = LevelTrail()
            if fps == 60, let button {
                let link = button.displayLink(target:self,selector:#selector(frame))
                link.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:60,preferred:60)
                display = link
                link.add(to:.main,forMode:.common)
            } else if fps > 0 {
                let t = Timer.scheduledTimer(withTimeInterval:1/Double(fps),repeats:true) { [weak self,weak mixer] _ in
                    MainActor.assumeIsolated {
                        guard let self, let mixer else { return }
                        self.tick(mixer)
                    }
                }
                t.tolerance = fps > 15 ? 0.001:0.008
                RunLoop.main.add(t,forMode:.common)
                timer = t
            }
        }
        // Render changes now instead of waiting for the next meter tick.
        lastSymbol = ""
        if rate > 0 { tick(mixer) } else { restore() }
    }

    private func restore() {
        let symbol = UserDefaults.standard.string(forKey:"menuSymbol") ?? "dna"
        guard symbol != lastSymbol else { return }
        lastSymbol = symbol
        if symbol == "dna" {
            button?.image = Self.strands(Strand(),colors:colors,glow:false)
            return
        }
        button?.image = NSImage(systemSymbolName:symbol,accessibilityDescription:"Arcveil") ?? NSImage(systemSymbolName:"waveform",accessibilityDescription:"Arcveil")
    }

    private func tick(_ mixer:Mixer) {
        let peak = mixer.sampleSignal()
        display(peak,signal:mixer.signal)
    }

    func display(_ peak:Float,signal:StrandSignal? = nil) {
        let old = trail.heights
        trail.push(peak)
        let now = ProcessInfo.processInfo.systemUptime
        if helix && (!trail.silent || signal?.active(now) == true) {
            lastSymbol = ""
            let frame = signal?.frame(now) ?? Strand(phase:Strand.phase(now),power:Double(peak))
            button?.image = Self.strands(frame,colors:colors,glow:glow,fullColor:!pulse)
            return
        }
        guard helix || old != trail.heights else { return }
        if trail.silent { restore(); return }
        lastSymbol = ""
        let bars = trail.heights
        let image = NSImage(size:NSSize(width:18,height:18),flipped:false) { _ in
            NSColor.black.setFill()
            for (i,h) in bars.enumerated() {
                let r = CGFloat(max(1,h))
                NSBezierPath(roundedRect:NSRect(x:CGFloat(i)*3.5+0.75,y:9-r,width:2.5,height:r*2),xRadius:1.25,yRadius:1.25).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Arcveil audio activity"
        button?.image = image
    }
    static func strands(_ frame:Strand,colors:[NSColor],glow:Bool,fullColor:Bool = false) -> NSImage {
        let size = NSSize(width:28,height:18)
        let image = NSImage(size:size,flipped:true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            frame.draw(context,size:size,colors:colors,glow:glow,fullColor:fullColor)
            return true
        }
        image.accessibilityDescription = "Arcveil helix"
        return image
    }
}

@MainActor final class QuickMenu: NSObject {
    let mixer: Mixer
    let open: (Bool)->Void
    init(_ mixer:Mixer,open:@escaping (Bool)->Void) {
        self.mixer = mixer
        self.open = open
    }
    func make() -> NSMenu {
        let menu = NSMenu()
        func add(_ name:String,_ symbol:String,_ action:Selector,_ key:String = "") {
            let item = menu.addItem(withTitle:name,action:action,keyEquivalent:key)
            item.target = self
            item.image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
        }
        add("Open Mixer","slider.horizontal.3",#selector(showMixer))
        add("Settings…","gearshape",#selector(settings),",")
        menu.addItem(.separator())
        add(mixer.paused ? "Resume Mixing":"Pause Mixing",mixer.paused ? "play":"pause",#selector(pause))
        add("Bypass Spatial Processing","waveform",#selector(bypass))
        menu.items.last?.state=mixer.spatialBypass ? .on:.off
        add("Reconnect Audio","arrow.clockwise",#selector(reconnect))
        if mixer.solo != nil { add("Clear Solo","headphones",#selector(clearSolo)) }
        add("Compact Mixer","rectangle.grid.1x2",#selector(compact))
        menu.items.last?.state = UserDefaults.standard.bool(forKey:"compact") ? .on:.off
        menu.addItem(.separator())
        add("Quit Arcveil","power",#selector(quit),"q")
        return menu
    }
    @objc private func showMixer() { open(false) }
    @objc private func settings() { open(true) }
    @objc private func bypass(){mixer.spatialBypass.toggle()}
    @objc private func reconnect(){mixer.reconnect()}
    @objc private func pause() { mixer.togglePause() }
    @objc private func clearSolo() { mixer.toggleSolo(nil) }
    @objc private func compact() {
        let prefs = UserDefaults.standard
        prefs.set(!prefs.bool(forKey:"compact"),forKey:"compact")
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
