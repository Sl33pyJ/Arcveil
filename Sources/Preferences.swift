import SwiftUI
import ServiceManagement

extension Panel {
    var preferences: some View {
        VStack(spacing:12) {
            HStack(spacing:3) {
                ForEach(0..<4,id:\.self) { i in
                    Button {
                        withAnimation(motion) { page = i }
                    } label: {
                        Label(["Style","Audio","Menu","General"][i], systemImage:["paintpalette","waveform","menubar.rectangle","gearshape"][i])
                            .font(.callout.weight(.medium)).frame(maxWidth:.infinity).padding(.vertical,7)
                            .foregroundStyle(page == i ? ice : .white.opacity(0.76))
                            .background { if page == i { pill("tab") } }
                    }.buttonStyle(Bloom(color:ice)).accessibilityAddTraits(page == i ? .isSelected:[])
                }
            }.padding(3).background(.black.opacity(0.18),in:Capsule())
            ViewThatFits(in:.vertical) {
                options.fixedSize(horizontal:false,vertical:true)
                ScrollView { options }
            }.frame(height:400,alignment:.top).modifier(Glass(tint:glassTint,radius:16,enabled:cards))
            .background(LinearGradient(colors:[ice.opacity(0.045),.clear,lilac.opacity(0.045)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
            .overlay(TraceBorder(radius:16,first:ice,second:lilac).opacity(cards ? 0.8:0.38))
        }
    }

    var options: some View {
        VStack(alignment:.leading,spacing:12) {
            switch page {
            case 1: audioOptions
            case 2: MenuOptions()
            case 3: GeneralOptions(tint:ice)
            default:
                if editingInk {
                    InkEditor(theme:preset,code:$customInk,enabled:$custom,editing:$editingInk)
                } else { appearanceOptions }
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
        .id(page).transition(reveal)
    }

    var audioOptions: some View {
        Group {
            Label(mixer.output.isEmpty ? "System default" : mixer.output,systemImage:"hifispeaker.2")
                .font(.headline).fixedSize(horizontal:false,vertical:true)
            Text("Follows your Mac’s output. Solo affects connected apps only. Click the link beside an app to disconnect it.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            HStack {
                Text("New source defaults").font(.headline)
                Info("New source defaults","Direct keeps original stereo. Arena preserves cues from games with headphone audio. Studio adds a small room and Cinema a larger one. Reset returns new apps to Direct at 75%.")
                Spacer()
                Button("Reset") { mixer.defaults = Mix() }.buttonStyle(Bloom(color:ice)).foregroundStyle(ice)
            }
            Text("These apply the first time you connect an app. Your existing mixes stay unchanged.")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing:4) {
                ForEach(Scene.allCases,id:\.rawValue) { scene in
                    Button { withAnimation(motion) { mixer.defaults.mode = scene.rawValue } } label: {
                        Text(scene.name).font(.callout).frame(maxWidth:.infinity).padding(.vertical,8)
                            .background(.white.opacity(0.045),in:Capsule())
                            .background { if mixer.defaults.scene == scene { pill("mode") } }
                    }.buttonStyle(Bloom(color:ice)).accessibilityAddTraits(scene == mixer.defaults.scene ? .isSelected:[])
                }
            }
            Text(mixer.defaults.scene.hint).font(.caption).foregroundStyle(ice)
            adjust("Volume",$mixer.defaults.volume,0...1)
            if mixer.defaults.mode >= 2 {
                adjust("Depth",$mixer.defaults.depth,0...1)
                adjust("Width",$mixer.defaults.width,0.7...1.3)
                Text("Depth adds room reflections. Width spreads stereo details away from the center. Set depth to 0% and width to 100% for neutral sound.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct GeneralOptions: View {
    let tint: Color
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var message = ""
    @AppStorage("showInfo") var showInfo = true
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            SettingSwitch("Launch at login",Binding(get:{login},set:{ enabled in
                do {
                    if enabled { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                    message = SMAppService.mainApp.status == .requiresApproval ? "Allow Arcveil in System Settings → Login Items." : ""
                } catch { message = error.localizedDescription }
                login = SMAppService.mainApp.status == .enabled
            }),"Start Arcveil automatically when you sign in to this Mac.")
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange) }
            SettingSwitch("Show info buttons",$showInfo,"Shows these small explanations throughout Arcveil. Turn this back on in General whenever you need them.")
            Divider()
            UpdateControls()
            Divider()
            Label("Keyboard controls",systemImage:"keyboard").font(.headline)
            Text("Use Tab to focus a slider and ← or → to fine-tune by 1%. Press Esc to dismiss the mixer.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            Label("Arcveil 0.7.0",systemImage:"waveform").font(.headline)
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
