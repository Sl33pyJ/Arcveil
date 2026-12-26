import SwiftUI

struct IconAction: View {
    @Environment(\.arcMotion) var animate
    @AppStorage("bloom") var bloom = true
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.ink) var palette
    let glyph: String
    let label: String
    var active = false
    let action: ()->Void
    @State private var hover = false
    var body: some View {
        Button(action:action) {
            Image(systemName:glyph).font(.system(size:13,weight:.semibold)).symbolRenderingMode(.hierarchical)
                .foregroundStyle(active ? palette.accent : palette[.icons].opacity(hover ? 1:0.77))
                .frame(width:28,height:28)
                .background(palette.accent.opacity(hover ? 0.19 : active ? 0.11:0),in:Circle())
                .shadow(color:palette.accent.opacity(bloom ? (hover ? 0.28 : active ? 0.34:0) : 0),radius:6)
                .animation(reduced || !animate ? nil:.easeOut(duration:0.14),value:hover)
                .contentShape(Rectangle())
        }.buttonStyle(Bloom(color:palette.accent)).help(label).accessibilityLabel(label)
        .onHover { hover = $0 }
    }
}

@MainActor final class PanelBudget: ObservableObject {
    @Published var homeGeneration = 0
    @Published var height:CGFloat = NSScreen.main.map { $0.visibleFrame.height-14 } ?? 800
}

struct Panel: View {
    @ObservedObject var budget = PanelBudget()
    @ObservedObject var mixer: Mixer
    @State var expanded: String?
    @State private var otherApps=false
    @State private var idleApps=false
    @State private var routingSource:String?
    @State var settings = false
    @ObservedObject private var releases = ReleaseCheck.shared
    @AppStorage("palette") var preset = Palette.ember
    @AppStorage("customInk") var customInk = ""
    @AppStorage("useCustomInk") var custom = false
    @State var editingInk = false
    var palette:Ink { Ink(preset,custom ? customInk:"") }
    @AppStorage("cards") var cards = true
    @AppStorage("tintStrength") var strength = 0.48
    @Environment(\.accessibilityReduceTransparency) var solid
    var ice: Color { palette.accent }
    var lilac: Color { palette.second }
    var glassTint: Color { palette[.glass].opacity(0.17+strength*0.32) }
    @AppStorage("compact") var compact = false
    @Environment(\.accessibilityReduceMotion) var reduced
    @AppStorage("bloom") var bloom = true
    @AppStorage("animate") var animate = true
    @ObservedObject var visibility = SourceVisibility.shared
    @AppStorage("mediaWidget") var mediaWidget = false
    @AppStorage("mediaSource") var mediaSource = ""
    @AppStorage("showOutputSources") var showOutputSources = true
    @State var inputs = false
    @State var page = 0
    @State var tip: Tip? = nil
    @AppStorage("meters") var meters = true
    @Namespace var selection
    var measure: ((CGFloat)->Void)? = nil
    var liveHelix: some View {
        MeterView(readout:mixer.readout) {
            Helix(color:palette[.strandB],secondary:palette[.strandA],signal:mixer.signal,glow:bloom,moves:animate && !reduced && !mixer.preview)
        }
    }
    var motion: Animation? { reduced || !animate ? nil : .timingCurve(0.22,0.75,0.26,1,duration:0.265) }
    var reveal: AnyTransition {
        guard motion != nil else { return .identity }
        return .asymmetric(insertion:.opacity.combined(with:.offset(y:-5)).combined(with:.scale(scale:0.986,anchor:.top)),
                           removal:.opacity.combined(with:.offset(y:3)))
    }
    var body: some View {
        VStack(spacing:12) {
            HStack(spacing:3) {
                Helix(color:ice,secondary:lilac,signal:StrandSignal(),glow:false,moves:false).frame(width:31,height:19).rotationEffect(.degrees(-40))
                    .frame(width:30,height:30)
                    .background(.black.opacity(0.35),in:RoundedRectangle(cornerRadius:9))
                    .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(.white.opacity(0.14)))
                    .padding(.trailing,3)
                Text(settings ? "Settings" : "Arcveil").contentTransition(.opacity).font(.system(size:18,weight:.semibold,design:.rounded))
                Spacer()
                IconAction(glyph:"cup.and.saucer",label:"Support sl33py_builds") {
                    NSWorkspace.shared.open(URL(string:"https://ko-fi.com/sl33pyt0ast")!)
                }
                IconAction(glyph:mixer.paused ? "play.fill":"pause.fill",label:mixer.paused ? "Resume mixing":"Release all audio to macOS",active:mixer.paused) {
                    mixer.togglePause()
                }
                if !settings && releases.available != nil {
                    Button("Update") { page = 3; withAnimation(motion) { settings = true } }.controlSize(.small)
                }
                IconAction(glyph:settings ? "chevron.backward":"gearshape.fill",label:settings ? "Close settings":"Settings",active:settings) {
                    withAnimation(motion == nil ? nil : .timingCurve(0.2,0.55,0.26,1,duration:0.245)) { settings.toggle() }
                }
            }
            ZStack(alignment:.top) {
                if settings {
                    preferences.transition(motion == nil ? .identity : .iris(outside:false,extent:budget.height)).zIndex(1)
                } else {
                    FittedPage(limit:max(90,budget.height-76)) {
                    VStack(spacing:12) {
                        if !compact && !inputs {
                            HStack {
                                VStack(alignment:.leading,spacing:6) {
                                    Text(mixer.paused ? "PAUSED":"OUTPUT").font(.caption2.weight(.bold)).tracking(1.4).foregroundStyle(ice)
                                    Text(mixer.output.isEmpty ? "System default" : mixer.output).font(.headline).lineLimit(1)
                                        .help(mixer.output)
                                }
                                Spacer(minLength:0)
                                liveHelix
                                    .frame(width:114,height:46)
                            }.padding(.horizontal,13).padding(.vertical,4)
                            .background {
                                ZStack {
                                    LinearGradient(colors:[ice.opacity(0.11),palette.base.opacity(0.36),lilac.opacity(0.095)],startPoint:.leading,endPoint:.trailing)
                                    DotField(color:ice).mask(LinearGradient(colors:[.clear,.clear,.white],startPoint:.leading,endPoint:.trailing))
                                }.clipShape(RoundedRectangle(cornerRadius:16))
                            }
                            .overlay(TraceBorder(radius:16,first:ice,second:lilac))
                        }
                        if !mixer.warning.isEmpty {
                            Text(mixer.warning).font(.callout).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
                        }
                        if !inputs { OutputControls(preview:mixer.preview) { mixer.refresh() } }
                        if mediaWidget && !inputs { MediaWidget(preview:mixer.preview) }
                        HStack {
                            Text(inputs ? "INPUTS":"SOURCES").font(.system(size:10,weight:.bold,design:.monospaced)).tracking(1.3).foregroundStyle(ice)
                            IconAction(glyph:"speaker.wave.2",label:"Output sources",active:!inputs) { inputs=false }
                            IconAction(glyph:"mic",label:"Microphones",active:inputs) { inputs=true }
                            if !inputs { Info("Mixer","Click + to link an app. The speaker mutes it, headphones solo it and the chain disconnects it. Open the sliders for sound modes. Pause releases audio to macOS, so muted apps can become audible.") }

                            Spacer()
                            if inputs { Text("Shared gain").font(.caption).foregroundStyle(.secondary) }
                            else if mixer.solo != nil {
                                Button("Clear solo") { mixer.toggleSolo(nil) }.buttonStyle(Bloom(color:ice)).foregroundStyle(ice)
                            } else { Text(mixer.paused ? "Paused" : !mixer.opening.isEmpty ? "Connecting…" : mixer.apps.isEmpty ? "Idle" : mixer.selected.isEmpty ? "Click + to connect" : "\(mixer.selected.count) pinned").foregroundStyle(.secondary).font(.caption) }
                        }.padding(.horizontal,4)
                        if inputs { MicControls() }
                        else if !showOutputSources {
                            Button("Sources hidden · manage visibility") { page=1; withAnimation(motion) { settings=true } }.buttonStyle(Bloom(color:ice))
                        }
                        else if mixer.apps.isEmpty {
                            VStack(spacing:7) {
                                Image(systemName:"music.note").font(.title2).foregroundStyle(ice)
                                Text("Play a song or video").font(.headline)
                                Text("Pick a source here to mix it.").foregroundStyle(.secondary)
                            }.padding(.vertical,20)
                        } else {
                            rows
                        }
                    }
                    }.transition(motion == nil ? .identity : .iris(outside:true,extent:budget.height))
                }
            }
        }.padding(15).frame(width:390).foregroundStyle(palette[.text])
        .fixedSize(horizontal:false,vertical:true)
        .onChange(of:budget.homeGeneration) {
            var transaction=Transaction();transaction.disablesAnimations=true
            withTransaction(transaction) { settings=false;page=0;editingInk=false;inputs=false }
        }
        .onGeometryChange(for:CGFloat.self) { $0.size.height } action: { measure?($0) }
        .frame(minHeight:0,maxHeight:.infinity,alignment:.top)
        .background {
            ZStack {
                if solid { palette.base }
                else {
                    palette.base.opacity(0.61+0.39*strength)
                    RadialGradient(colors:[ice.opacity(0.17),.clear],center:.topLeading,startRadius:0,endRadius:220)
                    RadialGradient(colors:[lilac.opacity(0.16),.clear],center:.bottomTrailing,startRadius:0,endRadius:210)
                }
                if bloom { Grain().opacity(0.024) }
            }
        }

        .modifier(Glass(tint:glassTint,radius:22,enabled:!cards))
        .background { if cards && !solid && !mixer.preview { Backdrop() } }
        .clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:22,style:.continuous).strokeBorder(LinearGradient(colors:[.white.opacity(0.13),.white.opacity(0.025),ice.opacity(0.08)],startPoint:.topLeading,endPoint:.bottomTrailing)))
        .environment(\.showTip,$tip.animation(motion))
        .disabled(tip != nil)
        .accessibilityHidden(tip != nil)
        .overlay {
            if let tip {
                ZStack {
                    RoundedRectangle(cornerRadius:22).fill(.black.opacity(0.55)).onTapGesture { self.tip = nil }
                    VStack(alignment:.leading,spacing:9) {
                        HStack {
                            Text(tip.title).font(.headline)
                            Spacer()
                            IconAction(glyph:"xmark",label:"Close help") { self.tip = nil }
                        }
                        Text(tip.detail).font(.callout).fixedSize(horizontal:false,vertical:true)
                    }.padding(14).frame(width:324).background(palette.base,in:RoundedRectangle(cornerRadius:16))
                    .overlay(RoundedRectangle(cornerRadius:16).stroke(ice.opacity(0.13)))
                }.transition(reveal)
            }
        }
        .onChange(of:expanded){SurroundTest.shared.stop()}
        .onChange(of:settings){SurroundTest.shared.stop()}
        .onChange(of:page){SurroundTest.shared.stop()}
        .onChange(of:inputs){SurroundTest.shared.stop()}
        .animation(motion,value:tip != nil)
        .environment(\.ink,palette)
        .animation(motion,value:preset)
        .animation(motion,value:cards)
        .animation(motion,value:compact)
        .animation(motion,value:mixer.apps.map(\.id))
        .animation(motion,value:routingSource)
        .animation(motion,value:mixer.focusedSource)
        .animation(motion,value:mixer.selected)
        .environment(\.arcMotion,animate).environment(\.colorScheme,palette.isLight ? .light:.dark).preferredColorScheme(palette.isLight ? .light:.dark).tint(ice)
    }
    var rows: some View {
        let allPinned=mixer.pinnedSources.filter{!visibility.hidden.contains($0.id)}
        let pinned=allPinned.filter{mixer.preview || !$0.processes.isEmpty || $0.id==mixer.focusedSource}
        let idle=allPinned.filter{!mixer.preview && $0.processes.isEmpty && $0.id != mixer.focusedSource}
        let others=mixer.apps.filter{!mixer.selected.contains($0.id) && !visibility.hidden.contains($0.id)}
        return VStack(spacing:7) {
            ForEach(pinned){app in row(app).disabled(mixer.paused).transition(reveal)
                .contextMenu {Button("Hide source",systemImage:"eye.slash"){visibility.set(app,hidden:true)}}
            }
            if !idle.isEmpty {
                DisclosureGroup(isExpanded:$idleApps.animation(motion)) {
                    VStack(spacing:2){ForEach(idle){app in row(app,idle:true)}}
                } label:{Text("Idle apps · \(idle.count)").font(.caption.weight(.medium)).foregroundStyle(.secondary)}
                .padding(.horizontal,7).padding(.vertical,4)
            }
            if !others.isEmpty {
                DisclosureGroup(isExpanded:$otherApps.animation(motion)) {
                    VStack(spacing:2){ForEach(others){app in row(app).disabled(mixer.paused)}}
                } label:{Text("Other apps · \(others.count)").font(.caption.weight(.medium)).foregroundStyle(.secondary)}
                .padding(.horizontal,7).padding(.vertical,4)
            }
        }
    }
    func row(_ app: Source,idle:Bool=false) -> some View {
        let id = app.id, m = mixer.mix(id), linked = mixer.selected.contains(id)
        let detailed=linked && !idle
        let tint = palette.tint(m.scene)
        return VStack(spacing:9) {
            HStack(spacing:7) {
                if detailed {
                    if let icon=app.icon{Image(nsImage:icon).resizable().frame(width:22,height:22)}
                    else{Image(systemName:"waveform").frame(width:22)}
                }
                Text(app.name).lineLimit(1).font(.system(size:13,weight:.medium)).help(app.name)
                Spacer(minLength:2)
                if linked {
                    Button(m.scene.name) { mixer.focusedSource=id; withAnimation(motion == nil ? nil : .spring(duration:0.39,bounce:0.14)) { expanded = expanded == id ? nil : id } }
                        .buttonStyle(Bloom(color:tint)).foregroundStyle(tint).font(.caption.bold())
                        .padding(.horizontal,9).padding(.vertical,5).background(tint.opacity(0.12),in:Capsule())
                    IconAction(glyph:"headphones",label:mixer.solo==id ? "Clear solo":"Solo \(app.name)",active:mixer.solo==id) {
                        mixer.toggleSolo(id)
                    }
                }
                IconAction(glyph:linked ? "link.circle.fill":"plus.circle",label:linked ? "Disconnect":"Connect to mixer",active:linked) {
                    withAnimation(motion) { mixer.toggle(id); expanded = linked ? nil:id }
                }
                IconAction(glyph:"eye.slash",label:"Hide \(app.name)") { withAnimation(motion) {visibility.set(app,hidden:true)} }
            }
            if detailed {
                if routingSource==id {
                    VStack(spacing:3) {
                        HStack {Text("Output").font(.caption2.weight(.medium)).foregroundStyle(.secondary);Spacer()}
                        outputChoice("Default · \(mixer.output)",nil,id)
                        ForEach(mixer.devices.filter{!$0.virtual}){device in outputChoice(device.name,device.uid,id)}
                    }.padding(9).background(palette.base.opacity(0.18),in:RoundedRectangle(cornerRadius:10)).transition(reveal)
                }
                HStack(spacing:6) {
                    if let status=mixer.routeStatus[id] {
                        Text(status).font(.caption2).foregroundStyle(.secondary).lineLimit(1).help(status)
                        if !status.hasPrefix("Waiting") && !status.hasPrefix("Choose") && !status.hasPrefix("Mono") {
                        Button {mixer.retry(id)} label:{Image(systemName:"arrow.clockwise").font(.caption)}.buttonStyle(Bloom(color:tint)).help("Retry output")
                        }
                    }
                }
                HStack(spacing:8) {
                    IconAction(glyph:m.mute ? "speaker.slash.fill":"speaker.wave.2",label:m.mute ? "Unmute \(app.name)":"Mute \(app.name)",active:m.mute) {
                        mixer.update(id) { $0.mute.toggle() }
                    }
                    MeterView(readout:mixer.readout) {
                        Fader(value:binding(id,\.volume),range:0...1,tint:tint,
                              pulse:meters && motion != nil && !m.mute ? mixer.volumePulse(id):0,volumeTrack:true)
                            .accessibilityLabel("Volume")
                    }
                    percentage(m.volume).font(.caption).frame(width:36)
                    Info("App volume","Drag the slider to set volume. The filled portion glows with this app’s audio. The speaker mutes it without changing your Mac’s volume. Open the sliders for listening modes.")
                    IconAction(glyph:"arrow.triangle.branch",label:"Output for \(app.name): \(mixer.destination(id)?.name ?? mixer.output)",active:routingSource==id) {
                        withAnimation(motion){routingSource=routingSource==id ? nil:id}
                    }
                    IconAction(glyph:"slider.horizontal.3",label:"Room settings",active:expanded==id) {
                        mixer.focusedSource=id
                        withAnimation(motion == nil ? nil : .spring(duration:0.39,bounce:0.14)) { expanded = expanded==id ? nil:id }
                    }
                }
                if expanded==id {
                    ChannelInputControls(mix:Binding(get:{mixer.mix(id)},set:{next in mixer.update(id){$0=next}}))
                    if m.inputDevice != nil {
                        MeterView(readout:mixer.readout) {
                            Text(mixer.channelStatus(id)).font(.caption2.monospaced()).foregroundStyle(.secondary)
                        }
                    }
                    VStack(spacing:9) {
                        HStack(spacing:4) {
                            ForEach(Scene.allCases,id:\.rawValue) { scene in
                                Button {
                                    SurroundTest.shared.stop(); withAnimation(motion) { mixer.update(id) { $0.mode = scene.rawValue } }
                                } label: {
                                    VStack(spacing:4) {
                                        Image(systemName:scene.glyph).frame(height:16)
                                        Text(scene.name).font(.caption.weight(.medium))
                                    }.frame(maxWidth:.infinity).padding(.vertical,7)
                                        .foregroundStyle(scene==m.scene ? tint:.white.opacity(0.72))
                                        .background(tint.opacity(0.045),in:RoundedRectangle(cornerRadius:10))
                                        .shadow(color:tint.opacity(bloom && scene==m.scene ? 0.48:0),radius:6)
                                }.buttonStyle(Bloom(color:tint)).accessibilityAddTraits(scene==m.scene ? .isSelected:[])
                            }
                        }.background(StretchSelection(index:Int(m.scene.rawValue),tint:tint,moves:motion != nil))
                        HStack {
                            Text(m.inputDevice == nil ? m.scene.hint:m.mode>=2 ? "Eight discrete speakers rendered to headphones.":"Stereo fold-down of the eight-channel source.").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
                            Info("Listening modes","Direct plays stereo with your volume setting. Native preserves existing binaural cues. Studio and Room render virtual speakers through fitted ear filters. These controls affect only this app.")
                        }
                        if m.mode>=2 {
                            SavedTunings(mix:Binding(get:{mixer.mix(id)},set:{next in mixer.update(id){$0=next}}))
                            SurroundTuner(tune:Binding(get:{mixer.mix(id).spatialTune},set:{next in mixer.update(id){$0.tuning=next}}),multichannel:m.inputDevice != nil)
                        }
                    }.transition(motion == nil ? .identity : .opacity.combined(with:.scale(scale:0.94,anchor:.top)))
                }
            }
        }.padding(detailed ? (compact ? 7:11):2)
        .modifier(Glass(tint:glassTint,radius:15,enabled:cards && detailed))
        .overlay(alignment:.bottom) { if !cards && detailed { Divider().opacity(0.42) } }
        .overlay {
            if detailed && (expanded == id || cards) {
                TraceBorder(radius:15,first:tint,second:ice).opacity(expanded == id ? 1:0.48)
            }
        }
    }
    func outputChoice(_ name:String,_ uid:String?,_ id:String)->some View {
        Button {
            mixer.update(id){$0.outputDevice=uid}
            withAnimation(motion){routingSource=nil}
        } label:{
            HStack {
                Text(name).font(.caption).lineLimit(1)
                Spacer()
                if mixer.mix(id).outputDevice==uid {Image(systemName:"checkmark").font(.caption2).foregroundStyle(ice)}
            }.padding(.horizontal,5).padding(.vertical,4).contentShape(Rectangle())
        }.buttonStyle(Bloom(color:ice)).foregroundStyle(palette[.text].opacity(0.85))
    }
    func binding(_ id:String,_ key:WritableKeyPath<Mix,Double>)->Binding<Double> {
        Binding(get:{mixer.mix(id)[keyPath:key]},set:{ v in mixer.update(id) { $0[keyPath:key] = v } })
    }
    func adjust(_ name:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View {
        HStack {
            Text(name).frame(width:42,alignment:.leading)
            Info(name,name == "Depth" ? "Adds quiet reflections like sound bouncing off walls. Lower this if voices feel too far away." : name == "Width" ? "100% is the original stereo spread. Move right for more separation or left to bring sounds closer together." : "Sets how loud this app plays relative to your Mac’s volume. At 100% Arcveil applies no volume reduction.")
            Fader(value:value,range:range,tint:lilac).accessibilityLabel(name)
            percentage(value.wrappedValue).frame(width:38)
        }.font(.caption)
    }
    func pill(_ id:String) -> some View {
        Capsule().fill(LinearGradient(colors:[ice.opacity(0.20),lilac.opacity(0.13)],startPoint:.leading,endPoint:.trailing))
            .overlay(Capsule().strokeBorder(ice.opacity(0.14),lineWidth:0.7))
            .shadow(color:ice.opacity(bloom ? 0.22:0),radius:5)
            .matchedGeometryEffect(id:id,in:selection)
    }
    func percentage(_ value:Double) -> some View {
        Text(value,format:.percent.precision(.fractionLength(0)))
            .monospacedDigit()
            .contentTransition(motion == nil ? .identity : .numericText(value:value*100))
            .animation(motion == nil ? nil : .easeOut(duration:0.105),value:Int((value*100).rounded()))
    }
    var appearanceOptions: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Appearance").font(.headline)
                Info("Theme","Choose a color palette for the mixer and Settings. The checkmark shows the active theme.")
                Spacer()
                Button { editingInk = true } label: {
                    Label(custom ? "Edit colors":"Custom",systemImage:"slider.horizontal.3")
                }.controlSize(.small).help("Customize colors for "+preset.rawValue)
            }
            ThemeLibrary(preset:$preset,code:$customInk,custom:$custom)
            HStack(spacing:4) {
                ForEach([true,false],id:\.self) { separate in
                    Button { cards = separate } label: {
                        Label(separate ? "Glass cards" : "Single surface",systemImage:separate ? "rectangle.grid.1x2":"rectangle")
                            .font(.callout.weight(.medium)).frame(maxWidth:.infinity).padding(.vertical,7)
                            .foregroundStyle(cards == separate ? ice:.secondary)
                            .background { if cards == separate { pill("layout") } }
                    }.buttonStyle(Bloom(color:ice)).accessibilityAddTraits(cards == separate ? .isSelected:[])
                }
                Info("Glass layout","Glass cards separates each app on its own blurred panel. Single surface uses one sheet of glass behind the entire mixer.")
            }.padding(3).background(.black.opacity(0.18),in:Capsule())
            HStack {
                Label("Transparency",systemImage:"square.on.square")
                Info("Transparency","Move right to see more of the desktop through Arcveil. Move left for better contrast. macOS Reduce Transparency overrides this.")
                Spacer()
                percentage(1-strength).foregroundStyle(ice)
            }.font(.callout.weight(.medium))
            Fader(value:Binding(get:{1-strength},set:{ strength = 1-$0 }),range:0...1,tint:ice)
                .accessibilityLabel("Menu transparency").disabled(solid)
            if solid { Text("Reduce Transparency is on in macOS.").font(.caption) }
            SettingSwitch("Compact mixer",$compact,"Hides the large output display and reduces spacing so more apps fit.")
            SettingSwitch("Glow effects",$bloom,"Adds a halo to active buttons and lights up the DNA strands on loud beats, including the menu icon.")
            SettingSwitch("Animations",$animate,"Smooths transitions and waveform movement inside the mixer. The live menu icon has its own switch.")
                .disabled(reduced)
            if reduced { Text("Reduce Motion is on in macOS.").font(.caption) }
        }
    }
}
