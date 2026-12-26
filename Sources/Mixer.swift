import CoreAudio
import AppKit
import SwiftUI

// Meter ticks invalidate only the small views that draw live audio.
@MainActor final class AudioReadout: ObservableObject {
    @Published var values = [String:Float]()
}

struct MeterView<Content:View>:View {
    @ObservedObject var readout:AudioReadout
    @ViewBuilder let content:()->Content
    var body: some View { content() }
}

@MainActor final class Mixer: ObservableObject {
    @Published var apps = [Source]()
    @Published var mixes = [String:Mix]()
    @Published var selected = Set<String>()
    @Published var solo: String?
    @Published var warning = ""
    @Published var output = ""
    private(set) var signal = StrandSignal()
    private(set) var sourceSignals = [String:StrandSignal]()
    private var samples = [String:(block:Int, time:Double)]()
    private var lastRead = -100.0

    // Both UI timers read the same envelope. Ignore stopped callbacks and stale hits.
    @discardableResult func sampleSignal() -> Float {
        let now = ProcessInfo.processInfo.systemUptime
        var peak:Float = 0, accent:Float = 0
        for (id,route) in routes {
            let engine = route.engine
            let count = engine.blocks.load(ordering:.relaxed)
            if samples[id]?.block != count { samples[id] = (count,now) }
            let hit = Float(bitPattern:engine.attack.exchange(0,ordering:.relaxed))
            let attack:Float = now-lastRead < 0.3 ? hit:0
            let audible = samples[id].map { now-$0.time < 0.075 } ?? false
            let level:Float = audible ? Float(bitPattern:engine.peak.load(ordering:.relaxed)):0
            peak = max(peak,level)
            accent = max(accent,attack)
            if meters?.isValid == true {
                sourceSignals[id,default:StrandSignal()].sample(Double(level),attack:Double(attack),at:now)
            }
        }
        lastRead = now
        signal.sample(Double(peak),attack:Double(accent),at:now)
        return peak
    }
    func volumePulse(_ id:String) -> Double {
        if preview { return Double(levels[id] ?? 0) }
        guard let source = sourceSignals[id] else { return 0 }
        let now = ProcessInfo.processInfo.systemUptime
        let hit = source.accents.last.map { $0.strength * exp(-max(0,now-$0.start)*8) } ?? 0
        return min(1,source.frame(now).power*0.68 + hit*0.74)
    }
    let readout = AudioReadout()
    var levels:[String:Float] {
        get { readout.values }
        set { readout.values = newValue }
    }
    @Published var paused = false
    private var routes = [String:Route]()
    private let audioQueue = DispatchQueue(label:"Arcveil.routeSetup",qos:.userInitiated)
    @Published private(set) var opening = [String:UUID]()
    private func retire(_ route:Route?) {
        guard let route else { return }
        if testing { route.stop() }
        else { audioQueue.async { route.stop() } }
    }
    private func connect(_ item:Source) {
        let id = item.id
        guard opening[id] == nil else { return }
        let request = UUID(), outputID = device, hz = rate, initial = mix(id)
        let silent = solo != nil && solo != id
        opening[id] = request
        audioQueue.async { [weak self] in
            let result = Result { try Route(item,device:outputID,rate:hz,mix:initial,silent:silent) }
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.opening[id] == request else {
                    if case let .success(route) = result { self.retire(route) }
                    return
                }
                self.opening.removeValue(forKey:id)
                guard !self.paused, self.selected.contains(id),
                      self.apps.first(where: { $0.id == id })?.processes == item.processes else {
                    if case let .success(route) = result { self.retire(route) }
                    return
                }
                switch result {
                case .success(let route): self.routes[id] = route
                case .failure(let error):
                    self.selected.remove(id)
                    self.blocked.insert(id)
                    self.warning = error.localizedDescription
                    if self.solo == id { self.solo = nil }
                }
                self.sync()
                self.onRefresh?()
            }
        }
    }
    func channelStatus(_ id:String)->String {
        guard let route=routes[id] else{return "Waiting for source audio on the selected input"}
        let mask=route.engine.channelActivity.load(ordering:.relaxed)
        let names=["FL","FR","C","LFE","RL","RR","SL","SR"]
        let active=names.enumerated().filter{mask & (1 << $0.offset) != 0}.map(\.element)
        return "\(route.inputChannels)-channel capture · " + (active.isEmpty ? "silent":active.joined(separator:" "))
    }
    var hasRoutes: Bool { !routes.isEmpty }
    var onRefresh: (() -> Void)?
    private var device: UInt32 = 0
    private var rate = 0.0
    private var timer: Timer?
    private var meters: Timer?
    private var missing = [String:Date]()
    var preview = false
    var testing = false
    private var blocked = Set<String>()
    private var saved = Set(UserDefaults.standard.stringArray(forKey:"connections") ?? [])
    func engine(_ id: String) -> Space? { routes[id]?.engine }
    func remember() {
        UserDefaults.standard.set(Array(saved.filter { !$0.hasPrefix("pid.") }),forKey:"connections")
    }
    init() {
        if let data = UserDefaults.standard.data(forKey:"mixes"),
           let saved = try? JSONDecoder().decode([String:Mix].self,from:data) { mixes = saved }
    }
    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }
    func showMeters(_ show: Bool) {
        meters?.invalidate()
        guard show else { sourceSignals.removeAll(); levels.removeAll(); return }
        sampleSignal()
        meters = Timer.scheduledTimer(withTimeInterval:1.0/30,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                let moving = self.signal.active(now)
                self.sampleSignal()
                let next = self.routes.mapValues { Float(bitPattern:$0.engine.peak.load(ordering:.relaxed)) }
                if moving || self.signal.active(now) || next != self.levels { self.levels = next }
            }
        }
    }
    @Published var defaults: Mix = UserDefaults.standard.data(forKey:"sourceDefaults")
        .flatMap { try? JSONDecoder().decode(Mix.self,from:$0) } ?? Mix() {
        didSet {
            if !testing && !preview { UserDefaults.standard.set(try? JSONEncoder().encode(defaults),forKey:"sourceDefaults") }
        }
    }
    func mix(_ id: String) -> Mix { mixes[id] ?? defaults }
    func update(_ id: String, _ change: (inout Mix)->Void) {
        var m = mix(id)
        change(&m)
        mixes[id] = m
        if !preview && !testing { UserDefaults.standard.set(try? JSONEncoder().encode(mixes),forKey:"mixes") }
        sync()
    }
    func toggleSolo(_ id: String?) {
        solo = solo == id ? nil : id
        sync()
    }
    func togglePause() {
        paused.toggle()
        if paused {Outputs.restoreSystemOutput()}
        refresh()
    }
    func sync() {
        for (id,route) in routes {
            route.engine.updateSpatial(mix(id))
            route.engine.controls.store(mix(id).packed(silent:solo != nil && solo != id),ordering:.relaxed)
        }
    }
    func toggle(_ id: String) {
        warning = ""
        blocked.remove(id)
        if selected.contains(id) {
            selected.remove(id); saved.remove(id)
            if solo == id { solo = nil }
        } else { selected.insert(id); saved.insert(id) }
        if selected.contains(id), mixes[id] == nil { update(id) { _ in } }
        if !testing && !preview { remember() }
        refresh()
    }
    func shutdown() {
        opening.removeAll()
        for route in routes.values { retire(route) }
        routes.removeAll()
        samples.removeAll()
        sourceSignals.removeAll()
        signal = StrandSignal()
        levels.removeAll()
        solo = nil
    }
    func refresh() {
        guard !preview else { return }
        defer { onRefresh?() }
        let current = Outputs.playback()
        let frequency = Hardware.read(current,kAudioDevicePropertyNominalSampleRate,0.0)
        if current != device || frequency != rate {
            shutdown()
            device = current; rate = frequency
            output = Hardware.string(current,kAudioObjectPropertyName)
        }
        let active = Hardware.sources()
        for app in active {
            missing.removeValue(forKey:app.id)
            if !testing && saved.contains(app.id) && !blocked.contains(app.id) && !selected.contains(app.id) {
                selected.insert(app.id)
            }
        }
        var visible = active
        for app in apps where !active.contains(where:{$0.id == app.id}) && selected.contains(app.id) {
            let since = missing[app.id] ?? Date()
            missing[app.id] = since
            if Date().timeIntervalSince(since)<3 { visible.append(app) }
            else { selected.remove(app.id); missing.removeValue(forKey:app.id) }
        }
        if apps.map(\.name) != visible.map(\.name) || apps.map(\.id) != visible.map(\.id) || apps.map(\.processes) != visible.map(\.processes) { apps = visible }
        if paused || selected.isEmpty { if !routes.isEmpty || !opening.isEmpty { shutdown() }; return }
        if NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == "Soundfield" || $0.localizedName == "ViPER4Mac" }) {
            shutdown(); blocked.formUnion(selected); selected.removeAll()
            warning = "Quit the other audio mixer before connecting a source."
            return
        }
        for id in Array(routes.keys) where !selected.contains(id) || routes[id]?.ids != visible.first(where:{$0.id==id})?.processes || routes[id]?.inputUID != (mix(id).inputDevice ?? "") || routes[id]?.sideFirst != (mix(id).sideFirst ?? false) {
            levels.removeValue(forKey:id)
            sourceSignals.removeValue(forKey:id)
            samples.removeValue(forKey:id)
            retire(routes.removeValue(forKey:id))
        }
        for item in visible where selected.contains(item.id) {
            // An open app can be linked and configured before it owns an audio stream.
            guard !item.processes.isEmpty else { continue }
            let id = item.id
            if mixes[id] == nil { update(id) { _ in } }
            do {
                if let route = routes[id] {
                    if route.engine.incompatible.load(ordering:.relaxed) ||
                        (Date().timeIntervalSince(route.start)>3 && route.stalled()) {
                        throw RouteError(message:"No compatible input stream. Check source output, audio recording permission and the 7.1 input device.")
                    }
                } else if testing {
                    routes[id] = try Route(item,device:device,rate:rate,mix:mix(id),silent:solo != nil && solo != id,testing:testing)
                } else { connect(item) }
            } catch {
                levels.removeValue(forKey:id)
                sourceSignals.removeValue(forKey:id)
                samples.removeValue(forKey:id)
                retire(routes.removeValue(forKey:id))
                selected.remove(id); blocked.insert(id)
                warning = error.localizedDescription
            }
        }
        if let solo, routes[solo] == nil && opening[solo] == nil { self.solo = nil }
        sync()
    }
}
