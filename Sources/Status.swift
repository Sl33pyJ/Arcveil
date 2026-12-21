import AppKit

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

    func configure(_ mixer:Mixer) {
        let prefs = UserDefaults.standard
        let enabled = prefs.bool(forKey:"liveIcon") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let fps = enabled && mixer.hasRoutes && !mixer.paused ? (prefs.bool(forKey:"ecoIcon") ? 6:15) : 0
        if fps != rate {
            timer?.invalidate()
            timer = nil
            rate = fps
            trail = LevelTrail()
            previous.removeAll()
            if fps > 0 {
                let t = Timer.scheduledTimer(withTimeInterval:1/Double(fps),repeats:true) { [weak self,weak mixer] _ in
                    MainActor.assumeIsolated {
                        guard let self, let mixer else { return }
                        self.tick(mixer)
                    }
                }
                t.tolerance = 0.008
                timer = t
            }
        }
        if trail.silent { restore() }
    }

    private func restore() {
        let symbol = UserDefaults.standard.string(forKey:"menuSymbol") ?? "waveform.and.person.filled"
        guard symbol != lastSymbol else { return }
        lastSymbol = symbol
        button?.image = NSImage(systemSymbolName:symbol,accessibilityDescription:"Arcveil") ?? NSImage(systemSymbolName:"waveform",accessibilityDescription:"Arcveil")
    }

    private func tick(_ mixer:Mixer) {
        var peak:Float = 0
        for id in mixer.selected {
            guard let dsp = mixer.engine(id) else { continue }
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
        guard old != trail.heights else { return }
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
