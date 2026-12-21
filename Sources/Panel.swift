import SwiftUI

struct IconAction: View {
    @Environment(\.arcMotion) var animate
    @AppStorage("bloom") var bloom = true
    @Environment(\.accessibilityReduceMotion) var reduced
    @AppStorage("palette") var palette = Palette.arc
    let glyph: String
    let label: String
    var active = false
    let action: ()->Void
    @State private var hover = false
    var body: some View {
        Button(action:action) {
            Image(systemName:glyph).font(.system(size:13,weight:.semibold)).symbolRenderingMode(.hierarchical)
                .foregroundStyle(active ? palette.accent : .white.opacity(hover ? 1:0.77))
                .frame(width:28,height:28)
                .background(palette.accent.opacity(hover ? 0.19 : active ? 0.11:0),in:Circle())
                .shadow(color:palette.accent.opacity(bloom ? (hover ? 0.28 : active ? 0.34:0) : 0),radius:6)
                .animation(reduced || !animate ? nil:.easeOut(duration:0.14),value:hover)
                .contentShape(Circle())
        }.buttonStyle(Bloom(color:palette.accent)).help(label).accessibilityLabel(label)
        .onHover { hover = $0 }
    }
}

struct Panel: View {
    @ObservedObject var mixer: Mixer
    @State var expanded: String?
    @State var settings = false
    @AppStorage("palette") var palette = Palette.arc
    @AppStorage("cards") var cards = true
    @AppStorage("tintStrength") var strength = 0.48
    @Environment(\.accessibilityReduceTransparency) var solid
    var ice: Color { palette.accent }
    var lilac: Color { palette.second }
    var glassTint: Color { palette.base.opacity(0.09+strength*0.34) }
    @AppStorage("compact") var compact = false
    @Environment(\.accessibilityReduceMotion) var reduced
    @AppStorage("bloom") var bloom = true
    @AppStorage("animate") var animate = true
    @State var page = 0
    @State var tip: Tip? = nil
    @AppStorage("meters") var meters = true
    @Namespace var selection
    var measure: ((CGFloat)->Void)? = nil
    var motion: Animation? { reduced || !animate ? nil : .timingCurve(0.22,0.75,0.26,1,duration:0.265) }
    var reveal: AnyTransition {
        guard motion != nil else { return .identity }
        return .asymmetric(insertion:.opacity.combined(with:.offset(y:-5)).combined(with:.scale(scale:0.986,anchor:.top)),
                           removal:.opacity.combined(with:.offset(y:3)))
    }
    var body: some View {
        VStack(spacing:12) {
            HStack(spacing:3) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:34,height:34)
                    .shadow(color:ice.opacity(bloom ? 0.21:0),radius:6)
                Text(settings ? "Settings" : "Arcveil").contentTransition(.opacity).font(.system(size:18,weight:.semibold,design:.rounded))
                if settings || compact {
                    Helix(color:ice,secondary:lilac,level:CGFloat(mixer.levels.values.max() ?? 0),
                          pulse:mixer.pulse,glow:bloom,moves:animate && !reduced && !mixer.preview)
                        .frame(width:59,height:23).padding(.leading,5)
                }
                Spacer()
                IconAction(glyph:"cup.and.saucer",label:"Support sl33py_builds") {
                    NSWorkspace.shared.open(URL(string:"https://ko-fi.com/sl33pyt0ast")!)
                }
                IconAction(glyph:mixer.paused ? "play.fill":"pause.fill",label:mixer.paused ? "Resume mixing":"Release all audio to macOS",active:mixer.paused) {
                    mixer.togglePause()
                }
                IconAction(glyph:settings ? "chevron.backward":"gearshape.fill",label:settings ? "Close settings":"Settings",active:settings) {
                    withAnimation(motion == nil ? nil : .easeInOut(duration:0.36)) { settings.toggle() }
                }
            }
            ZStack(alignment:.top) {
                if settings {
                    preferences.transition(motion == nil ? .identity : .unroll).zIndex(1)
                } else {
                    VStack(spacing:12) {
                        if !compact {
                            HStack {
                                VStack(alignment:.leading,spacing:6) {
                                    Text(mixer.paused ? "PAUSED":"OUTPUT").font(.caption2.weight(.bold)).tracking(1.4).foregroundStyle(ice)
                                    Text(mixer.output.isEmpty ? "System default" : mixer.output).font(.headline).lineLimit(1)
                                        .help(mixer.output)
                                }
                                Spacer(minLength:0)
                                Helix(color:ice,secondary:lilac,level:CGFloat(mixer.levels.values.max() ?? 0),
                                      pulse:mixer.pulse,glow:bloom,moves:animate && !reduced && !mixer.preview)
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
                        HStack {
                            Text("SOURCES").font(.system(size:10,weight:.bold,design:.monospaced)).tracking(1.3).foregroundStyle(ice)
                            Info("Mixer","Click + to link an app. The speaker mutes it, headphones solo it and the chain disconnects it. Open the sliders for sound modes. Pause releases audio to macOS, so muted apps can become audible.")
                            if compact { Text(mixer.output).font(.caption).lineLimit(1).foregroundStyle(.secondary) }
                            Spacer()
                            if mixer.solo != nil {
                                Button("Clear solo") { mixer.toggleSolo(nil) }.buttonStyle(Bloom(color:ice)).foregroundStyle(ice)
                            } else { Text(mixer.paused ? "Paused" : !mixer.opening.isEmpty ? "Connecting…" : mixer.apps.isEmpty ? "Idle" : mixer.selected.isEmpty ? "Click + to connect" : "\(mixer.selected.count) connected").foregroundStyle(.secondary).font(.caption) }
                        }.padding(.horizontal,4)
                        if mixer.apps.isEmpty {
                            VStack(spacing:7) {
                                HelixFrame(color:ice,secondary:lilac,phase:0.6,age:10,power:0.25,glow:bloom).frame(width:68,height:27)
                                Text("Play a song or start a game").font(.headline)
                                Text("Pick a source here to mix it.").foregroundStyle(.secondary)
                            }.padding(.vertical,20)
                        } else {
                            if mixer.apps.count > 2 {
                                ScrollViewReader { reader in
                                    ScrollView { rows.padding(.vertical,4) }.frame(height:340)
                                        .onChange(of:expanded) { _, id in
                                            if let id { withAnimation(motion) { reader.scrollTo(id,anchor:.center) } }
                                        }
                                }
                            } else { rows }
                        }
                    }.transition(motion == nil ? .identity : .asymmetric(
                        insertion:.opacity.animation(.easeOut(duration:0.14).delay(0.20)),
                        removal:.opacity.animation(.easeIn(duration:0.11))))
                }
            }
        }.padding(15).frame(width:390).foregroundStyle(.white)
        .fixedSize(horizontal:false,vertical:true)
        .onGeometryChange(for:CGFloat.self) { $0.size.height } action: { measure?($0) }
        .frame(minHeight:0,maxHeight:.infinity,alignment:.top)
        .background {
            ZStack {
                if solid { palette.base }
                else {
                    palette.base.opacity(0.50+0.50*strength)
                    RadialGradient(colors:[ice.opacity(0.17),.clear],center:.topLeading,startRadius:0,endRadius:220)
                    RadialGradient(colors:[lilac.opacity(0.16),.clear],center:.bottomTrailing,startRadius:0,endRadius:210)
                }
                if bloom { Grain().opacity(0.024) }
            }
        }

        .modifier(Glass(tint:glassTint,radius:22,enabled:!cards))
        .background { if cards && !solid && !mixer.preview { Backdrop() } }
        .clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:22,style:.continuous).strokeBorder(LinearGradient(colors:[.white.opacity(0.38),.white.opacity(0.07),ice.opacity(0.22)],startPoint:.topLeading,endPoint:.bottomTrailing)))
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
                    .overlay(RoundedRectangle(cornerRadius:16).stroke(ice.opacity(0.36)))
                }.transition(reveal)
            }
        }
        .animation(motion,value:tip != nil)
        .animation(motion,value:palette)
        .animation(motion,value:cards)
        .animation(motion,value:compact)
        .animation(motion,value:mixer.apps.map(\.id))
        .environment(\.arcMotion,animate).preferredColorScheme(.dark).tint(ice)
    }
    var rows: some View {
        VStack(spacing:7) {
            ForEach(mixer.apps) { app in
                row(app).disabled(mixer.paused).transition(reveal)
            }
        }
    }
    func row(_ app: Source) -> some View {
        let id = app.id, m = mixer.mix(id), linked = mixer.selected.contains(id)
        let tint = palette.tint(m.scene)
        return VStack(spacing:9) {
            HStack(spacing:7) {
                if let icon = app.icon { Image(nsImage:icon).resizable().frame(width:24,height:24) }
                else { Image(systemName:"waveform").frame(width:24) }
                Text(app.name).lineLimit(1).font(.system(size:13,weight:.medium)).help(app.name)
                Spacer(minLength:2)
                if linked {
                    Button(m.scene.name) { withAnimation(motion) { expanded = expanded == id ? nil : id } }
                        .buttonStyle(Bloom(color:tint)).foregroundStyle(tint).font(.caption.bold())
                        .padding(.horizontal,9).padding(.vertical,5).background(tint.opacity(0.12),in:Capsule())
                    IconAction(glyph:"headphones",label:mixer.solo==id ? "Clear solo":"Solo \(app.name)",active:mixer.solo==id) {
                        mixer.toggleSolo(id)
                    }
                }
                IconAction(glyph:linked ? "link.circle.fill":"plus.circle",label:linked ? "Disconnect":"Connect to mixer",active:linked) {
                    withAnimation(motion) { mixer.toggle(id); expanded = linked ? nil:id }
                }
            }
            if linked {
                HStack(spacing:8) {
                    IconAction(glyph:m.mute ? "speaker.slash.fill":"speaker.wave.2",label:m.mute ? "Unmute \(app.name)":"Mute \(app.name)",active:m.mute) {
                        mixer.update(id) { $0.mute.toggle() }
                    }
                    Fader(value:binding(id,\.volume),range:0...1,tint:tint).accessibilityLabel("Volume")
                    percentage(m.volume).font(.caption).frame(width:36)
                    Info("App volume","Drag the slider to change this app’s level. The speaker mutes it without changing your Mac’s volume. Open the sliders for listening modes.")
                    IconAction(glyph:"slider.horizontal.3",label:"Room settings",active:expanded==id) {
                        withAnimation(motion) { expanded = expanded==id ? nil:id }
                    }
                }
                if meters { GeometryReader { geo in
                    Capsule().fill(LinearGradient(colors:[lilac,tint,ice],startPoint:.leading,endPoint:.trailing))
                        .frame(width:geo.size.width*CGFloat(min(1,mixer.levels[id] ?? 0)))
                        .shadow(color:tint.opacity(bloom ? 0.55:0),radius:3)
                }.frame(height:2).background(.white.opacity(0.07)).animation(motion == nil ? nil : .linear(duration:0.065),value:mixer.levels[id]) }
                if expanded==id {
                    VStack(spacing:9) {
                        HStack(spacing:4) {
                            ForEach(Scene.allCases,id:\.rawValue) { scene in
                                Button {
                                    withAnimation(motion) { mixer.update(id) { $0.mode = scene.rawValue } }
                                } label: {
                                    VStack(spacing:4) {
                                        Image(systemName:scene.glyph).frame(height:16)
                                        Text(scene.name).font(.caption.weight(.medium))
                                    }.frame(maxWidth:.infinity).padding(.vertical,7)
                                        .foregroundStyle(scene==m.scene ? tint:.white.opacity(0.72))
                                        .background(tint.opacity(scene==m.scene ? 0.19:0.045),in:RoundedRectangle(cornerRadius:10))
                                        .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(tint.opacity(scene==m.scene ? 0.42:0)))
                                        .shadow(color:tint.opacity(bloom && scene==m.scene ? 0.48:0),radius:6)
                                }.buttonStyle(Bloom(color:tint)).accessibilityAddTraits(scene==m.scene ? .isSelected:[])
                            }
                        }
                        HStack {
                            Text(m.scene.hint).font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
                            Info("Listening modes","Direct plays stereo with your volume setting. Arena leaves game positioning intact. Studio and Cinema add room reflections. These controls affect only this app.")
                        }
                        if m.mode>=2 {
                            adjust("Depth",binding(id,\.depth),0...1)
                            adjust("Width",binding(id,\.width),0.7...1.3)
                        }
                    }.transition(reveal)
                }
            }
        }.padding(compact ? 7:11)
        .modifier(Glass(tint:glassTint,radius:15,enabled:cards))
        .overlay(alignment:.bottom) { if !cards { Divider() } }
        .overlay {
            if expanded == id && linked || cards {
                TraceBorder(radius:15,first:tint,second:ice).opacity(expanded == id ? 1:0.48)
            }
        }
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
            .overlay(Capsule().strokeBorder(ice.opacity(0.3),lineWidth:0.7))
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
                Text(palette.rawValue).font(.caption).foregroundStyle(ice)
            }
            Swatches(choice:$palette)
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
            SettingSwitch("Button glow",$bloom,"Adds soft light around active and pressed buttons.")
            SettingSwitch("Animations",$animate,"Smooths transitions and waveform movement inside the mixer. The live menu icon has its own switch.")
                .disabled(reduced)
            if reduced { Text("Reduce Motion is on in macOS.").font(.caption) }
        }
    }
}
