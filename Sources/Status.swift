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

@MainActor final class StatusMeter {
    weak var button: NSStatusBarButton?
    private var timer: Timer?
    private var trail = LevelTrail()
    private var previous = [String:Int]()
    private var lastSymbol = ""
    private var rate = 0
    private var helix = true
    private var pulse = true
    private var hit = -100.0
    private var power = 0.0
    private var colors = [NSColor.systemCyan,NSColor.systemPurple]
    private var glow = true

    func configure(_ mixer:Mixer) {
        let prefs = UserDefaults.standard
        let enabled = prefs.bool(forKey:"liveIcon") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let previousStyle = helix
        helix = !prefs.bool(forKey:"barMeter")
        let nextPulse = helix && !prefs.bool(forKey:"fullColorIcon")
        if nextPulse != pulse { lastSymbol = ""; pulse = nextPulse }
        let palette = Palette(rawValue:prefs.string(forKey:"palette") ?? "") ?? .arc
        let nextColors = [NSColor(palette.second),NSColor(palette.accent)]
        let previousGlow = glow
        if nextColors != colors { lastSymbol = ""; colors = nextColors }
        glow = prefs.object(forKey:"bloom") == nil || prefs.bool(forKey:"bloom")
        if previousGlow != glow { lastSymbol = "" }
        let fps = enabled && mixer.hasRoutes && !mixer.paused ? (prefs.bool(forKey:"ecoIcon") ? 6:(helix ? 24:15)) : 0
        if fps != rate || previousStyle != helix {
            timer?.invalidate()
            timer = nil
            rate = fps
            trail = LevelTrail()
            previous.removeAll()
            hit = -100
            power = 0
            for id in mixer.selected { mixer.engine(id)?.iconAttack.store(false,ordering:.relaxed) }
            if fps > 0 {
                let t = Timer.scheduledTimer(withTimeInterval:1/Double(fps),repeats:true) { [weak self,weak mixer] _ in
                    MainActor.assumeIsolated {
                        guard let self, let mixer else { return }
                        self.tick(mixer)
                    }
                }
                t.tolerance = 0.008
                RunLoop.main.add(t,forMode:.common)
                timer = t
            }
        }
        if trail.silent { restore() }
    }

    private func restore() {
        let symbol = UserDefaults.standard.string(forKey:"menuSymbol") ?? "dna"
        guard symbol != lastSymbol else { return }
        lastSymbol = symbol
        if symbol == "dna" {
            button?.image = Self.strands(phase:0.54,age:10,power:0,colors:colors,glow:glow,pulse:pulse)
            return
        }
        button?.image = NSImage(systemSymbolName:symbol,accessibilityDescription:"Arcveil") ?? NSImage(systemSymbolName:"waveform",accessibilityDescription:"Arcveil")
    }

    private func tick(_ mixer:Mixer) {
        var peak:Float = 0
        for id in mixer.selected {
            guard let dsp = mixer.engine(id) else { continue }
            if dsp.iconAttack.exchange(false,ordering:.relaxed) { hit = ProcessInfo.processInfo.systemUptime }
            let count = dsp.blocks.load(ordering:.relaxed)
            if previous.updateValue(count,forKey:id) != count {
                peak = max(peak,Float(bitPattern:dsp.peak.load(ordering:.relaxed)))
            }
        }
        display(peak)
    }

    func display(_ peak:Float) {
        let old = trail.heights
        trail.push(peak)
        let now = ProcessInfo.processInfo.systemUptime
        if helix && (!trail.silent || now-hit < 0.42) {
            lastSymbol = ""
            power += (sqrt(Double(max(0,min(1,peak))))-power)*0.46
            button?.image = Self.strands(phase:Strand.phase(now),age:now-hit,power:power,colors:colors,glow:glow,pulse:pulse)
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
    // Draw the same rotating strands with fewer crossbars at menu-bar scale.
    static func strands(phase:Double,age:Double,power:Double,colors:[NSColor],glow:Bool,pulse:Bool = false) -> NSImage {
        let image = NSImage(size:NSSize(width:28,height:18),flipped:true) { _ in
            // The outside frame stays fixed so other status items never shift.
            let fraction = max(0, min(1, 1-age/0.23))
            let flash = pulse ? fraction*fraction*(3-2*fraction) : 1
            let radius = pulse ? 3.65 + 1.85*power + 1.35*flash : 4.75 + power + 1.15*exp(-age*8)
            let span = pulse ? 20 + 2.5*power + 1.5*flash : 24
            func point(_ t:Double,_ side:Double) -> NSPoint {
                .init(x:14+span*(t-0.5),y:9+side*radius*sin(Strand.angle(t,phase)))
            }
            let rungs = NSBezierPath()
            for i in 0...8 {
                let t = Double(i)/8
                rungs.move(to:point(t,1)); rungs.line(to:point(t,-1))
            }
            NSColor.white.withAlphaComponent(pulse ? 0.44+0.28*flash : 0.72).setStroke()
            rungs.lineWidth = 0.85
            rungs.stroke()
            for (i,side) in [1.0,-1.0].enumerated() {
                let path = NSBezierPath()
                path.move(to:point(0,side))
                for j in 1...40 { path.line(to:point(Double(j)/40,side)) }
                path.lineCapStyle = .round
                NSColor.black.withAlphaComponent(0.55).setStroke()
                path.lineWidth = 2.95
                path.stroke()
                if glow && flash > 0 {
                    colors[i].withAlphaComponent(0.18*flash).setStroke()
                    path.lineWidth = 3.7
                    path.stroke()
                }
                let tint = colors[i].usingColorSpace(.sRGB) ?? colors[i]
                let white = NSColor(srgbRed:1,green:1,blue:1,alpha:0.78)
                let ink = pulse ? white.blended(withFraction:flash,of:tint) : tint.blended(withFraction:0.16,of:.white)
                (ink ?? white).setStroke()
                path.lineWidth = 2.0
                path.stroke()
                let t = pulse ? age/0.23 : age*2.7-0.1
                if (0...1).contains(t) {
                    let p = point(t,side)
                    NSColor.white.setFill()
                    NSBezierPath(ovalIn:NSRect(x:p.x-1.3,y:p.y-1.3,width:2.6,height:2.6)).fill()
                }
            }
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
        if mixer.solo != nil { add("Clear Solo","headphones",#selector(clearSolo)) }
        add("Compact Mixer","rectangle.grid.1x2",#selector(compact))
        menu.items.last?.state = UserDefaults.standard.bool(forKey:"compact") ? .on:.off
        menu.addItem(.separator())
        add("Quit Arcveil","power",#selector(quit),"q")
        return menu
    }
    @objc private func showMixer() { open(false) }
    @objc private func settings() { open(true) }
    @objc private func pause() { mixer.togglePause() }
    @objc private func clearSolo() { mixer.toggleSolo(nil) }
    @objc private func compact() {
        let prefs = UserDefaults.standard
        prefs.set(!prefs.bool(forKey:"compact"),forKey:"compact")
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
