import SwiftUI
import CoreAudio
import AppKit

@MainActor final class SourceVisibility: ObservableObject {
    static let shared = SourceVisibility()
    @Published private(set) var hidden: Set<String>
    @Published private(set) var names: [String:String]
    init() {
        hidden = Set(UserDefaults.standard.stringArray(forKey:"hiddenSources") ?? [])
        names = UserDefaults.standard.dictionary(forKey:"hiddenSourceNames") as? [String:String] ?? [:]
    }
    func set(_ source:Source, hidden value:Bool) {
        if value { hidden.insert(source.id); names[source.id] = source.name }
        else { hidden.remove(source.id); names.removeValue(forKey:source.id) }
        save()
    }
    func restore() { hidden = []; names = [:]; save() }
    private func save() {
        UserDefaults.standard.set(Array(hidden),forKey:"hiddenSources")
        UserDefaults.standard.set(names,forKey:"hiddenSourceNames")
    }
}

struct InputDevice: Identifiable, Sendable {
    let id:UInt32
    let name:String
    let volume:Double
    let elements:[UInt32]
}
enum Microphones {
    static func inputs() -> [InputDevice] {
        var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDevices,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        var size:UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Hardware.system,&address,0,nil,&size) == 0 else { return [] }
        var ids = [UInt32](repeating:0,count:Int(size)/4)
        guard AudioObjectGetPropertyData(Hardware.system,&address,0,nil,&size,&ids) == 0 else { return [] }
        return ids.compactMap { id in
            // Exclude the mixer's own process-tap capture aggregates.
            let name=Hardware.string(id,kAudioObjectPropertyName)
            guard !name.hasPrefix("Arcveil · ") else { return nil }
            var config = AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyStreamConfiguration,mScope:kAudioDevicePropertyScopeInput,mElement:0)
            var bytes:UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id,&config,0,nil,&bytes) == 0,bytes > 0 else { return nil }
            let memory = UnsafeMutableRawPointer.allocate(byteCount:Int(bytes),alignment:MemoryLayout<AudioBufferList>.alignment)
            defer { memory.deallocate() }
            guard AudioObjectGetPropertyData(id,&config,0,nil,&bytes,memory) == 0 else { return nil }
            let channels = UnsafeMutableAudioBufferListPointer(memory.assumingMemoryBound(to:AudioBufferList.self)).reduce(0) { $0 + Int($1.mNumberChannels) }
            guard channels > 0 else { return nil }
            var candidates:[UInt32] = []
            var levels:[Float32] = []
            for element in 0...channels {
                var key = AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyVolumeScalar,mScope:kAudioDevicePropertyScopeInput,mElement:UInt32(element))
                var settable:DarwinBoolean = false
                var value:Float32 = 0
                var length = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectIsPropertySettable(id,&key,&settable) == 0, settable.boolValue,
                   AudioObjectGetPropertyData(id,&key,0,nil,&length,&value) == 0 {
                    candidates.append(UInt32(element)); levels.append(value)
                    if element == 0 { break }
                }
            }
            return InputDevice(id:id,name:Hardware.string(id,kAudioObjectPropertyName),volume:levels.isEmpty ? 0:Double(levels.reduce(0,+)/Float(levels.count)),elements:candidates)
        }.sorted { $0.name < $1.name }
    }
    static func set(_ device:InputDevice, _ value:Double) -> Bool {
        guard value.isFinite,!device.elements.isEmpty else { return false }
        var success = true
        for element in device.elements {
            var key = AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyVolumeScalar,mScope:kAudioDevicePropertyScopeInput,mElement:element)
            var gain = Float32(max(0,min(1,value)))
            if AudioObjectSetPropertyData(device.id,&key,0,nil,UInt32(MemoryLayout<Float32>.size),&gain) != 0 { success = false }
        }
        return success
    }
}
@MainActor final class MicModel:ObservableObject {
    @Published var devices = [InputDevice]()
    @Published var apps = [Source]()
    @Published var error = ""
    private var beforeMute = [UInt32:Double]()
    var timer:Timer?
    func refresh() { devices = Microphones.inputs(); apps = Hardware.sources(input:true) }
    func start() {
        refresh(); timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }
    func stop() { timer?.invalidate(); timer = nil }
    func mute(_ device:InputDevice) {
        if device.volume > 0 { beforeMute[device.id]=device.volume; set(device,0) }
        else { set(device,beforeMute[device.id] ?? 0.5) }
    }
    func set(_ d:InputDevice,_ value:Double) {
        error = Microphones.set(d,value) ? "":"This device could not change its input gain."
        devices = devices.map { $0.id == d.id ? InputDevice(id:d.id,name:d.name,volume:value,elements:d.elements):$0 }
    }
}
struct MicControls:View {
    @StateObject private var model = MicModel()
    @State private var expanded = false
    @Environment(\.ink) var palette
    var primary:InputDevice? {
        let id=Hardware.read(Hardware.system,kAudioHardwarePropertyDefaultInputDevice,UInt32(0))
        return model.devices.first { $0.id == id } ?? model.devices.first
    }
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if let device=primary {
                input(device)
            } else {
                Label("No microphone connected",systemImage:"mic.slash").font(.callout).foregroundStyle(.secondary).padding(10)
            }
            HStack {
                Info("Microphone controls","Device gain is shared across every app using that microphone. The mute button sets shared gain to zero and restores it when pressed again. Fixed-gain devices use hardware controls. For independent per-app levels on macOS, use each app’s input settings.")
                Spacer()
                if model.devices.count>1 {
                    Button {
                        withAnimation(.easeOut(duration:0.18)) { expanded.toggle() }
                    } label: {
                        HStack(spacing:5) {
                            Text(expanded ? "Fewer inputs":"Other inputs · \(model.devices.count-1)")
                            Image(systemName:expanded ? "chevron.up":"chevron.down").font(.system(size:9,weight:.semibold))
                        }.font(.caption).foregroundStyle(.secondary).contentShape(Rectangle())
                    }.buttonStyle(Bloom(color:palette.accent))
                }
            }.padding(.horizontal,4)
            if expanded {
                ForEach(model.devices.filter { $0.id != primary?.id }) { device in input(device) }
            }
            if !model.apps.isEmpty {
                HStack(spacing:6) {
                    Image(systemName:"mic.fill").font(.caption).foregroundStyle(palette.accent)
                    Text(model.apps.map(\.name).joined(separator:" · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }.padding(.horizontal,5).help("Apps currently using microphone inputs")
            }
            if !model.error.isEmpty { Text(model.error).font(.caption).foregroundStyle(.orange) }
        }.onAppear { model.start() }.onDisappear { model.stop() }
    }
    func input(_ device:InputDevice)->some View {
        VStack(spacing:8) {
            HStack(spacing:7) {
                Image(systemName:"mic").foregroundStyle(palette.accent)
                Menu {
                    ForEach(model.devices){candidate in
                        Button {
                            var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultInputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),id=candidate.id
                            model.error=AudioObjectSetPropertyData(Hardware.system,&key,0,nil,4,&id)==0 ? "":"Could not change the default microphone."
                            model.refresh()
                        } label:{
                            if candidate.id==primary?.id{Label(candidate.name,systemImage:"checkmark")}
                            else{Text(candidate.name)}
                        }
                    }
                } label:{Text(device.name).font(.callout.weight(.medium)).lineLimit(1)}
                .menuStyle(.borderlessButton).fixedSize(horizontal:false,vertical:true)
                .accessibilityLabel("Default microphone: \(device.name)")
                Spacer(minLength:0)
                if device.elements.isEmpty {
                    Image(systemName:"lock").font(.caption).foregroundStyle(.secondary).help("This device uses hardware gain controls.")
                } else {
                    Text(device.volume,format:.percent.precision(.fractionLength(0))).monospacedDigit().font(.caption).foregroundStyle(.secondary)
                    IconAction(glyph:device.volume == 0 ? "mic.slash":"mic",label:device.volume == 0 ? "Restore shared input gain":"Mute shared input gain",active:device.volume == 0) { model.mute(device) }
                }
            }
            if !device.elements.isEmpty {
                Fader(value:Binding(get:{model.devices.first{$0.id==device.id}?.volume ?? device.volume},set:{model.set(device,$0)}),range:0...1,tint:palette.accent)
                    .accessibilityLabel(device.name + " shared input gain")
            }
        }.padding(11).background(palette.accent.opacity(0.055),in:RoundedRectangle(cornerRadius:14))
    }
}

struct Playing:Equatable,Sendable {
    var id = "", name = "", title = "", artist = ""
    var playing = false
    var window = 0, tab = 0
    var url = ""
}
enum PlayerScript {
    static let players = [("com.apple.Music","Music"),("com.spotify.client","Spotify"),("com.apple.Safari","Safari"),("com.google.Chrome","Google Chrome")]
    static func run(_ script:String) -> (String,String) {
        let process = Process(),out = Pipe(),error = Pipe()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/osascript")
        process.arguments = ["-e",script]
        process.standardOutput = out; process.standardError = error
        do { try process.run() } catch { return ("","Could not start media controls.") }
        let cancel = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline:.now()+3,execute:cancel)
        process.waitUntilExit(); cancel.cancel()
        let message = String(data:error.fileHandleForReading.readDataToEndOfFile(),encoding:.utf8) ?? ""
        return (String(data:out.fileHandleForReading.readDataToEndOfFile(),encoding:.utf8)?.trimmingCharacters(in:.whitespacesAndNewlines) ?? "",
                process.terminationStatus == 0 ? "":message.contains("-1743") ? "Allow Arcveil in System Settings → Privacy & Security → Automation.":message.contains("JavaScript") ? "Enable JavaScript from Apple Events in your browser’s developer menu.":"Player unavailable or did not respond. Check Automation permissions.")
    }
    static func read(_ id:String,_ name:String) -> (Playing?,String) {
        if id == "com.apple.Music" || id == "com.spotify.client" {
            let script = """
            tell application id "\(id)"
                if player state is stopped then return ""
                return (name of current track) & (ASCII character 9) & (artist of current track) & (ASCII character 9) & (player state as text)
            end tell
            """
            let (text,error) = run(script)
            let fields = text.components(separatedBy:"\t")
            guard fields.count == 3 else { return (nil,error) }
            return (Playing(id:id,name:name,title:fields[0],artist:fields[1],playing:fields[2] == "playing"),error)
        }
        // Only YouTube and YouTube Music tabs are eligible for browser controls.
        let js = "(()=>{let v=document.querySelector('video,audio');return v?JSON.stringify({title:document.title,playing:!v.paused}):''})()"
        let execute = id == "com.apple.Safari" ? "do JavaScript \"\(js)\" in t":"execute t javascript \"\(js)\""
        let script = """
        tell application id "\(id)"
            repeat with w in windows
                repeat with n from 1 to count of tabs of w
                    set t to tab n of w
                    set u to URL of t
                    if u starts with "https://www.youtube.com/" or u starts with "https://music.youtube.com/" then
                        set payload to \(execute)
                        if payload is not "" then return (id of w as text) & (ASCII character 9) & (n as text) & (ASCII character 9) & u & (ASCII character 9) & payload
                    end if
                end repeat
            end repeat
        end tell
        return ""
        """
        let (text,error) = run(script)
        let fields = text.components(separatedBy:"\t")
        guard fields.count == 4, let data=fields[3].data(using:.utf8),let json=try? JSONSerialization.jsonObject(with:data) as? [String:Any] else { return (nil,error) }
        return (Playing(id:id,name:name,title:json["title"] as? String ?? "YouTube",artist:"YouTube",playing:json["playing"] as? Bool ?? false,window:Int(fields[0]) ?? 0,tab:Int(fields[1]) ?? 0,url:fields[2]),error)
    }
    static func command(_ player:Playing,_ action:String) -> String {
        guard players.contains(where:{$0.0 == player.id}) else { return "Player unavailable." }
        if player.id == "com.apple.Music" || player.id == "com.spotify.client" {
            guard ["playpause","next track","previous track"].contains(action) else { return "" }
            let command = action == "playpause" ? (player.playing ? "pause":"play") : action
            return run("tell application id \"\(player.id)\" to \(command)").1
        }
        guard action == "playpause",player.window > 0,player.tab > 0 else { return "" }
        let js = "(()=>{let v=document.querySelector('video,audio');if(v){if(v.paused)v.play();else v.pause()}})()"
        let encoded = String(data:try! JSONEncoder().encode(player.url),encoding:.utf8)!
        let execute = player.id == "com.apple.Safari" ? "do JavaScript \"\(js)\" in t":"execute t javascript \"\(js)\""
        return run("""
        tell application id "\(player.id)"
            set t to tab \(player.tab) of window id \(player.window)
            if URL of t is \(encoded) then
                \(execute)
            end if
        end tell
        """).1
    }
}
@MainActor final class MediaModel:ObservableObject {
    static let shared = MediaModel()
    @Published var current:Playing?
    @Published var error = ""
    @Published var busy = false
    private var timer:Timer?
    private var configured = ""
    private let queue = DispatchQueue(label:"Arcveil.media",qos:.utility)
    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval:3,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }
    func stop() { timer?.invalidate(); timer=nil }
    func refresh() {
        guard UserDefaults.standard.bool(forKey:"mediaWidget") else { return }
        let preferred = UserDefaults.standard.string(forKey:"mediaSource") ?? ""
        if preferred != configured { configured=preferred; current=nil }
        guard !busy else { return }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let list = PlayerScript.players.filter { running.contains($0.0) && (preferred.isEmpty || preferred == $0.0) }
        busy = true
        queue.async {
            var results = [Playing](),error = ""
            for (id,name) in list {
                let (player,issue) = PlayerScript.read(id,name)
                if let player {
                    results.append(player)
                    if player.playing { break }
                }
                if !issue.isEmpty { error = issue }
            }
            let next = results.first(where: { $0.playing }) ?? results.first
            let issue = error
            Task { @MainActor in
                self.busy=false
                if (UserDefaults.standard.string(forKey:"mediaSource") ?? "") != preferred {
                    self.refresh();return
                }
                self.current=next; self.error=next == nil ? issue:""
            }
        }
    }
    func command(_ action:String) {
        guard let player = current,!busy else { return }
        let preferred=UserDefaults.standard.string(forKey:"mediaSource") ?? ""
        guard preferred.isEmpty || preferred == player.id else { refresh(); return }
        busy = true
        queue.async {
            let issue = PlayerScript.command(player,action)
            Task { @MainActor in
                self.busy=false; self.error=issue
                if issue.isEmpty && action == "playpause" && self.current?.id == player.id {
                    self.current?.playing = !player.playing
                }
                DispatchQueue.main.asyncAfter(deadline:.now()+0.3) { self.refresh() }
            }
        }
    }
}
struct MediaWidget:View {
    var preview = false
    @ObservedObject var media = MediaModel.shared
    @AppStorage("bloom") var bloom = true
    @AppStorage("animate") var animate = true
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.ink) var palette
    var body:some View {
        HStack(spacing:10) {
            Image(systemName:"music.note").foregroundStyle(palette.accent)
                .shadow(color:palette.accent.opacity(bloom && media.current?.playing == true ? 0.4:0),radius:4)
                .frame(width:26,height:30)
            VStack(alignment:.leading,spacing:3) {
                Text(media.current?.title ?? (media.busy ? "Loading music…":"No supported player active")).font(.callout.weight(.semibold)).lineLimit(1)
                    .shadow(color:palette.accent.opacity(bloom && media.current?.playing == true ? 0.35:0),radius:4)
                Text(media.error.isEmpty ? media.current.map { [$0.artist,$0.name].filter{!$0.isEmpty}.joined(separator:" · ") } ?? "Choose a player in Audio settings" : media.error)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).help(media.error)
            }.frame(maxWidth:.infinity,alignment:.leading)
            HStack(spacing:0){
            if let player=media.current {
                if player.id == "com.apple.Music" || player.id == "com.spotify.client" {
                    IconAction(glyph:"backward.end.fill",label:"Previous track") { media.command("previous track") }
                }
                IconAction(glyph:player.playing ? "pause.fill":"play.fill",label:player.playing ? "Pause music":"Play music",active:player.playing) { media.command("playpause") }
                if player.id == "com.apple.Music" || player.id == "com.spotify.client" {
                    IconAction(glyph:"forward.end.fill",label:"Next track") { media.command("next track") }
                }
            }
            }
        }.disabled(media.busy)
        .padding(10)
        .background {
            PlaybackGlow(color:palette.accent,second:palette.second,
                         playing:media.current?.playing == true,glow:bloom,moves:animate && !reduced)
        }
        .onAppear { if !preview { media.start() } }.onDisappear { media.stop() }
    }
}


// Only the background samples time. Song labels and controls stay still.
struct PlaybackGlow:View {
    let color:Color,second:Color
    let playing:Bool,glow:Bool,moves:Bool
    var body:some View {
        TimelineView(.animation(minimumInterval:1.0/30,paused:!playing || !glow || !moves)) { time in
            let wave = playing && moves ? 0.5+0.5*sin(time.date.timeIntervalSinceReferenceDate*1.1):0.5
            RoundedRectangle(cornerRadius:14).fill(
                LinearGradient(colors:[color.opacity(glow && playing ? 0.09+wave*0.035:0.035),
                                       color.opacity(0.025),
                                       second.opacity(glow && playing ? 0.045+wave*0.025:0.02)],
                               startPoint:.leading,endPoint:.trailing))
                .shadow(color:color.opacity(glow && playing ? 0.055+wave*0.025:0),radius:7)
        }.allowsHitTesting(false)
    }
}
