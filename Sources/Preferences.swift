import SwiftUI
import ServiceManagement

extension Panel {
    var preferences: some View {
        VStack(spacing:12) {
            HStack(spacing:3) {
                ForEach(0..<4,id:\.self) { i in
                    Button {
                        guard page != i else { return }
                        withAnimation(motion == nil ? nil : InterfaceMotion.tab) { page = i }
                    } label: {
                        Label(["Style","Audio","Menu","General"][i], systemImage:["paintpalette","waveform","menubar.rectangle","gearshape"][i])
                            .font(.callout.weight(.medium)).frame(maxWidth:.infinity).padding(.vertical,7)
                            .foregroundStyle(page == i ? ice : palette[.text].opacity(0.76))
                            .background { if page == i { pill("tab").allowsHitTesting(false) } }
                            // The icon, label gap and padding share a single hit target.
                            .contentShape(Rectangle())
                    }.buttonStyle(Bloom(color:ice)).accessibilityAddTraits(page == i ? .isSelected:[])
                }
            }.padding(3).background(.black.opacity(0.18),in:Capsule())
            FittedPage(limit:max(90,budget.height-123)) { options }.modifier(Glass(tint:glassTint,radius:16,enabled:cards))
            .background(LinearGradient(colors:[ice.opacity(0.045),.clear,lilac.opacity(0.045)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
            .overlay(TraceBorder(radius:16,first:ice,second:lilac).opacity(cards ? 0.8:0.38))
        }
    }

    var options: some View {
        VStack(alignment:.leading,spacing:12) {
            switch page {
            case 1: audioOptions
            case 2: MenuOptions()
            case 3: GeneralOptions(tint:ice){setupVisible=true}
            default:
                if editingInk {
                    InkEditor(theme:preset,code:$customInk,enabled:$custom,editing:$editingInk)
                } else { appearanceOptions }
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
        .id(page).transition(motion == nil ? .identity : .opacity)
    }

    var utilityOptions:some View {
        VStack(alignment:.leading,spacing:10) {
            SettingSwitch("Music player",$mediaWidget,"Show a compact player above your sources. Controls target the selected player. macOS supports Apple Music, Spotify and YouTube tabs in Safari or Chrome. Browser control requires JavaScript from Apple Events.")
            if mediaWidget {
                Picker("Music source",selection:$mediaSource) {
                    Text("Automatic · supported players").tag("")
                    ForEach(PlayerScript.players,id:\.0) { item in Text(item.1).tag(item.0) }
                }
                .onChange(of:mediaSource) { MediaModel.shared.refresh() }
                Text("Allow Automation when requested. Safari or Chrome YouTube controls also need JavaScript from Apple Events enabled in the browser.").font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            SettingSwitch("Show output sources",$showOutputSources,"Hide the entire output source list, including apps that start later. Audio routing and mix settings stay active. Microphone and music controls remain available.")
            HStack {
                Text("Source visibility").font(.headline)
                Info("Source visibility","Hidden apps stay connected with their current mix. Hiding only removes their card. Right-click a source to hide it. Restore it here whenever you need it.")
                Spacer()
                Button("Show all") { visibility.restore(); showOutputSources=true }.buttonStyle(Bloom(color:ice))
                Button("Hide all") { for app in mixer.apps { visibility.set(app,hidden:true) } }.buttonStyle(Bloom(color:ice))
            }
            ForEach(mixer.apps) { app in
                HStack { Text(app.name).lineLimit(1); Spacer()
                    Button(visibility.hidden.contains(app.id) ? "Show":"Hide") { visibility.set(app,hidden:!visibility.hidden.contains(app.id)) }.buttonStyle(Bloom(color:ice))
                }
            }
            ForEach(visibility.hidden.subtracting(Set(mixer.apps.map(\.id))).sorted(),id:\.self) { id in
                HStack { Text(visibility.names[id] ?? id).lineLimit(1); Spacer()
                    Button("Show") { visibility.set(Source(id:id,name:visibility.names[id] ?? id,processes:[],icon:nil),hidden:false) }.buttonStyle(Bloom(color:ice))
                }
            }
        }
    }

    var audioOptions: some View {
        Group {
            SettingSwitch("Bypass spatial processing",$mixer.spatialBypass,"Compare the original signal while keeping each app’s volume, mute and output. Your saved sound settings stay unchanged.")
            DefaultDevices(preview:mixer.preview) { mixer.refresh() }
            Divider()
            AudioStatus(mixer:mixer)
            Divider()
            utilityOptions
            Divider()
            Label(mixer.output.isEmpty ? "System default" : mixer.output,systemImage:"hifispeaker.2")
                .font(.headline).fixedSize(horizontal:false,vertical:true)
            Text("Uses your selected physical output. Solo affects connected apps only. Click the link beside an app to disconnect it.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            HStack {
                Text("New source defaults").font(.headline)
                Info("New source defaults","Direct keeps original stereo. Native preserves binaural cues. Studio and Room render virtual speakers. Discrete 7.1 requires separately supplied channels. Reset returns new apps to Direct at 75%.")
                Spacer()
                Button("Reset") { mixer.defaults = Mix() }.buttonStyle(Bloom(color:ice)).foregroundStyle(ice)
            }
            Text("These apply the first time you connect an app. Your existing mixes stay unchanged.")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing:4) {
                ForEach(Scene.allCases,id:\.rawValue) { scene in
                    Button { withAnimation(motion) { mixer.defaults.selectScene(scene.rawValue) } } label: {
                        Text(scene.name).font(.callout).frame(maxWidth:.infinity).padding(.vertical,8)
                            .background(.white.opacity(0.045),in:Capsule())
                            .background { if mixer.defaults.scene == scene { pill("mode") } }
                    }.buttonStyle(Bloom(color:ice)).accessibilityAddTraits(scene == mixer.defaults.scene ? .isSelected:[])
                }
            }
            Text(mixer.defaults.scene.hint).font(.caption).foregroundStyle(ice)
            adjust("Volume",$mixer.defaults.volume,0...1)
            SavedTunings(mix:$mixer.defaults)
            if mixer.defaults.mode >= 2 {
                SurroundTuner(tune:Binding(get:{mixer.defaults.spatialTune},set:{mixer.defaults.tuning=$0}),reference:mixer.defaults.mode==3 ? .room:.fitted)
            }
        }
    }
}

struct GeneralOptions: View {
    let tint: Color
    var setup:()->Void = {}
    @State private var login = false
    @State private var message = ""
    @AppStorage("showInfo") var showInfo = true
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            Button("Setup guide",action:setup).buttonStyle(Bloom(color:tint))
            SettingSwitch("Launch at login",Binding(get:{login},set:{ enabled in
                do {
                    if enabled { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                    message = SMAppService.mainApp.status == .requiresApproval ? "Allow Arcveil in System Settings → Login Items." : ""
                } catch { message = error.localizedDescription }
                login = SMAppService.mainApp.status == .enabled
            }),"Start Arcveil automatically when you sign in to this Mac.")
            .onAppear { login = SMAppService.mainApp.status == .enabled }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange) }
            SettingSwitch("Show info buttons",$showInfo,"Shows these small explanations throughout Arcveil. Turn this back on in General whenever you need them.")
            Divider()
            UpdateControls()
            Divider()
            Label("Keyboard controls",systemImage:"keyboard").font(.headline)
            Text("Use Tab to focus a slider and ← or → to fine-tune by 1%. Press Esc to dismiss the mixer.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            Label("Arcveil 0.13.0",systemImage:"waveform").font(.headline)
            Text("Made by sl33py_builds · GPLv3").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("GitHub") { NSWorkspace.shared.open(URL(string:"https://github.com/Sl33pyJ/Arcveil")!) }.buttonStyle(Bloom(color:tint)).foregroundStyle(tint)
                Button("Release notes") { NSWorkspace.shared.open(URL(string:"https://github.com/Sl33pyJ/Arcveil/releases")!) }.buttonStyle(Bloom(color:tint)).foregroundStyle(tint)
                Spacer()
                Button("Quit Arcveil") { NSApp.terminate(nil) }.buttonStyle(Bloom(color:tint)).keyboardShortcut("q")
            }
        }
    }
}
