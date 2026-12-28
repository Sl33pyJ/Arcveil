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
    @Published var devices=[PlaybackDevice]()
    @Published var routeStatus=[String:String]()
    @Published var focusedSource:String?
    private var retryAfter=[String:Date]()
    private var failures=[String:Int]()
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
    @Published var spatialBypass=UserDefaults.standard.bool(forKey:"spatialBypass") {
        didSet {if !testing && !preview {UserDefaults.standard.set(spatialBypass,forKey:"spatialBypass")};sync()}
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
    func captureMix(_ item:Source)->Mix {
        let requested=mix(item.id)
        return requested.capture(onSelectedInput:requested.inputDevice.map{Hardware.usesOutput(item,uid:$0)} ?? false)
    }
    func capturing71(_ id:String)->Bool { (routes[id]?.inputChannels ?? 0)>=8 }
    private func connect(_ item:Source) {
        let id = item.id
        guard opening[id] == nil else { return }
        guard let destination=destination(id) else {routeStatus[id]="Connect selected output";return}
        let request = UUID(), outputID = destination.id, hz = Hardware.read(destination.id,kAudioDevicePropertyNominalSampleRate,0.0), initial = captureMix(item).processing(bypass:spatialBypass)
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
                      self.apps.first(where: { $0.id == id })?.processes == item.processes,
                      self.destination(id)?.id==outputID,self.captureMix(item).inputDevice==initial.inputDevice,self.mix(id).sideFirst==initial.sideFirst else {
                    if case let .success(route) = result { self.retire(route) }
                    return
                }
                switch result {
                case .success(let route): self.routes[id] = route;self.routeStatus.removeValue(forKey:id);self.retryAfter.removeValue(forKey:id);self.failures.removeValue(forKey:id)
                case .failure(let error):
                    self.failed(id,error.localizedDescription)
                }
                self.sync()
                self.onRefresh?()
            }
        }
    }
    func destination(_ id:String)->PlaybackDevice? {
        if let uid=mix(id).outputDevice{return devices.first{$0.uid==uid && !$0.virtual}}
        return devices.first{$0.id==Outputs.playback(devices) && !$0.virtual}
    }
    func failed(_ id:String,_ message:String){
        routeStatus[id]=message
        failures[id,default:0]+=1
        retryAfter[id]=Date().addingTimeInterval(min(30,Double(failures[id,default:1]*3)))
    }
    func reconnect(){
        let savedSolo=solo
        shutdown();solo=savedSolo;retryAfter.removeAll();failures.removeAll();routeStatus.removeAll()
        refresh()
    }
    func audioReport()->String {
        var lines=["Arcveil audio status", "System: macOS " + ProcessInfo.processInfo.operatingSystemVersionString,
                   "Mixing: " + (paused ? "paused":"running"),"Spatial bypass: " + (spatialBypass ? "on":"off")]
        for app in pinnedSources {
            let m=mix(app.id)
            let state=routes[app.id].map { "\($0.inputChannels) channels · output \(Int($0.outputRate)) Hz" } ?? "not connected"
            lines.append("\(app.name): \(m.scene.name) · \(state) · \(routeStatus[app.id] ?? "ready")")
            if let engine=routes[app.id]?.engine,m.mode>=2 {
                let prepared=engine.head.roomSettings
                lines.append(String(format:"  Room requested %.2f / prepared %.2f · decay requested %.2f / prepared %.2f s",m.spatialTune.values[23],prepared.0,m.spatialTune.values[26],prepared.1))
            }
        }
        return lines.joined(separator:"\n")
    }
    func retry(_ id:String){retryAfter.removeValue(forKey:id);failures.removeValue(forKey:id);routeStatus.removeValue(forKey:id);refresh()}
    var pinnedSources:[Source]{apps.filter{selected.contains($0.id)}.sorted{a,b in
        if (a.id==focusedSource) != (b.id==focusedSource){return a.id==focusedSource}
        if a.processes.isEmpty != b.processes.isEmpty{return !a.processes.isEmpty}
        return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
    }}
    func channelStatus(_ id:String)->String {
        guard let route=routes[id] else{return routeStatus[id] ?? "Waiting for app audio"}
        let mask=route.engine.channelActivity.load(ordering:.relaxed)
        let names=["FL","FR","C","LFE","RL","RR","SL","SR"]
        let active=names.enumerated().filter{mask & (1 << $0.offset) != 0}.map(\.element)
        return "\(route.inputChannels>=8 ? "7.1 input" : "Stereo input") · " + (active.isEmpty ? "silent":active.joined(separator:" "))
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
    var discover:()->[Source] = {Hardware.sources()}
    var outputInventory:()->[PlaybackDevice] = Outputs.devices
    private var sourceNames=UserDefaults.standard.dictionary(forKey:"sourceNames") as? [String:String] ?? [:]
    private var saved = Set(UserDefaults.standard.stringArray(forKey:"connections") ?? [])
    func engine(_ id: String) -> Space? { routes[id]?.engine }
    func remember() {
        UserDefaults.standard.set(Array(saved.filter { !$0.hasPrefix("pid.") }),forKey:"connections")
    }
    init() {
        selected=saved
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
        let previous=mix(id)
        var m = previous
        change(&m)
        mixes[id] = m
        if !preview && !testing { UserDefaults.standard.set(try? JSONEncoder().encode(mixes),forKey:"mixes") }
        if previous.outputDevice != m.outputDevice || previous.inputDevice != m.inputDevice || previous.stereoFallback != m.stereoFallback || previous.sideFirst != m.sideFirst {
            opening.removeValue(forKey:id);retire(routes.removeValue(forKey:id));retryAfter.removeValue(forKey:id);routeStatus.removeValue(forKey:id)
            focusedSource=id;refresh()
        }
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
            route.engine.updateSpatial(mix(id).processing(bypass:spatialBypass))
            route.engine.controls.store(mix(id).processing(bypass:spatialBypass).packed(silent:solo != nil && solo != id),ordering:.relaxed)
        }
    }
    func toggle(_ id: String) {
        warning = ""
        retryAfter.removeValue(forKey:id);routeStatus.removeValue(forKey:id)
        if selected.contains(id) {
            selected.remove(id); saved.remove(id)
            if solo == id { solo = nil }
        } else { selected.insert(id); saved.insert(id);focusedSource=id }
        if selected.contains(id),let app=apps.first(where:{$0.id==id}) {
            sourceNames[id]=app.name
            if !testing && !preview {UserDefaults.standard.set(sourceNames,forKey:"sourceNames")}
        }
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
        let inventory=outputInventory()
        if devices != inventory {devices=inventory}
        let current = Outputs.playback(devices)
        let frequency = Hardware.read(current,kAudioDevicePropertyNominalSampleRate,0.0)
        if current != device || frequency != rate {
            device = current; rate = frequency
            output = Hardware.string(current,kAudioObjectPropertyName)
        }
        let active = discover()
        for app in active {
            missing.removeValue(forKey:app.id)
            if !testing && saved.contains(app.id) && !selected.contains(app.id) {
                selected.insert(app.id)
            }
        }
        var visible = active
        for app in apps where !active.contains(where:{$0.id == app.id}) && selected.contains(app.id) {
            visible.append(Source(id:app.id,name:app.name,processes:[],icon:app.icon))
        }
        for id in selected where !visible.contains(where:{$0.id==id}) {
            let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)
            visible.append(Source(id:id,name:sourceNames[id] ?? url?.deletingPathExtension().lastPathComponent ?? id,processes:[],icon:url.map{NSWorkspace.shared.icon(forFile:$0.path)}))
        }
        if apps.map(\.name) != visible.map(\.name) || apps.map(\.id) != visible.map(\.id) || apps.map(\.processes) != visible.map(\.processes) { apps = visible }
        if paused || selected.isEmpty { if !routes.isEmpty || !opening.isEmpty { shutdown() }; return }
        if NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == "Soundfield" || $0.localizedName == "ViPER4Mac" }) {
            shutdown()
            warning = "Quit the other audio mixer before connecting a source."
            return
        }
        for id in Array(routes.keys) where !selected.contains(id) || routes[id]?.ids != visible.first(where:{$0.id==id})?.processes || routes[id]?.inputUID != (visible.first(where:{$0.id==id}).map{captureMix($0).inputDevice ?? ""} ?? "") || routes[id]?.sideFirst != (mix(id).sideFirst ?? false) {
            levels.removeValue(forKey:id)
            sourceSignals.removeValue(forKey:id)
            samples.removeValue(forKey:id)
            retire(routes.removeValue(forKey:id))
        }
        for item in visible where selected.contains(item.id) {
            // An open app can be linked and configured before it owns an audio stream.
            guard !item.processes.isEmpty else {routeStatus[item.id]="Waiting for app audio";continue}
            let id = item.id
            let capture=captureMix(item)
            let fallback=mix(id).inputDevice != nil && capture.inputDevice == nil
            guard let target=destination(id) else {retire(routes.removeValue(forKey:id));routeStatus[id]="Connect selected output";continue}
            let targetRate=Hardware.read(target.id,kAudioDevicePropertyNominalSampleRate,0.0)
            if let route=routes[id],route.outputDevice != target.id || route.outputRate != targetRate {retire(routes.removeValue(forKey:id));retryAfter.removeValue(forKey:id)}
            if let input=capture.inputDevice,!Hardware.usesOutput(item,uid:input) {
                opening.removeValue(forKey:id);retire(routes.removeValue(forKey:id))
                routeStatus[id]="Choose the 7.1 input in this app"
                continue
            }
            if let deadline=retryAfter[id],deadline>Date(){continue}
            if mixes[id] == nil { update(id) { _ in } }
            do {
                if let route = routes[id] {
                    if route.engine.incompatible.load(ordering:.relaxed) {
                        throw RouteError(message:"Output format changed. Reconnecting…")
                    }
                    if route.stalled(){routeStatus[id]=capture.inputDevice == nil ? "Waiting for stereo audio":"Waiting for audio on the 7.1 device"}
                    else if target.channels==1 {routeStatus[id]="Mono output · use stereo for surround"}
                    else if fallback {routeStatus[id]="Stereo active · 7.1 input not in use"}
                    else {routeStatus.removeValue(forKey:id)}
                } else if testing {
                    routes[id] = try Route(item,device:target.id,rate:targetRate,mix:capture.processing(bypass:spatialBypass),silent:solo != nil && solo != id,testing:testing)
                } else { connect(item) }
            } catch {
                levels.removeValue(forKey:id)
                sourceSignals.removeValue(forKey:id)
                samples.removeValue(forKey:id)
                retire(routes.removeValue(forKey:id))
                failed(id,error.localizedDescription)
            }
        }
        sync()
    }
}
