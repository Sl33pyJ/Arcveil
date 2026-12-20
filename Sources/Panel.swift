import SwiftUI

let ice = Color(red:0.39,green:0.91,blue:0.89)
let lilac = Color(red:0.72,green:0.64,blue:1)
extension Scene {
    var tint: Color { [Color.white,ice,lilac,Color.orange][rawValue] }
}

struct Field: View {
    var color: Color
    var intensity: CGFloat
    var body: some View {
        Canvas { c,s in
            for i in 0..<18 {
                let t = CGFloat(i)/17
                var path = Path()
                for x in 0...120 {
                    let u = CGFloat(x)/120
                    let envelope = sin(u * .pi)
                    let wave = sin(6*u+2.9*t+intensity*0.9)*envelope
                    let y = 0.53 + wave*(0.24+0.12*intensity) + (t-0.5)*0.34
                    let point = CGPoint(x:u*s.width,y:y*s.height)
                    if x==0 { path.move(to:point) } else { path.addLine(to:point) }
                }
                c.stroke(path,with:.linearGradient(Gradient(colors:[color.opacity(0),color,lilac,ice.opacity(0.1)]),startPoint:.zero,endPoint:CGPoint(x:s.width,y:0)),lineWidth:0.8)
            }
        }.accessibilityHidden(true)
    }
}

struct IconAction: View {
    let glyph: String
    let label: String
    var active = false
    let action: ()->Void
    @State private var hover = false
    var body: some View {
        Button(action:action) {
            Image(systemName:glyph).font(.system(size:13,weight:.medium))
                .foregroundStyle(active ? ice : .white.opacity(hover ? 1:0.77))
                .frame(width:28,height:28)
                .background(.white.opacity(hover ? 0.15 : active ? 0.08:0),in:Circle())
                .contentShape(Circle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
        .onHover { hover = $0 }
    }
}

struct Panel: View {
    @ObservedObject var mixer: Mixer
    @State var expanded: String?
    @State private var settings = false
    @AppStorage("compact") var compact = false
    @Environment(\.accessibilityReduceMotion) var reduced
    var motion: Animation? { reduced ? nil : .snappy(duration:0.24) }
    var body: some View {
        VStack(spacing:12) {
            HStack(spacing:3) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:30,height:30)
                Text("Arcveil").font(.system(size:18,weight:.semibold,design:.rounded))
                Spacer()
                IconAction(glyph:"cup.and.saucer",label:"Support sl33py_builds") {
                    NSWorkspace.shared.open(URL(string:"https://ko-fi.com/sl33pyt0ast")!)
                }
                IconAction(glyph:mixer.paused ? "play.fill":"pause.fill",label:mixer.paused ? "Resume mixing":"Release all audio to macOS",active:mixer.paused) {
                    mixer.paused.toggle(); mixer.refresh()
                }
                IconAction(glyph:settings ? "xmark":"gearshape",label:settings ? "Close settings":"Settings",active:settings) {
                    withAnimation(motion) { settings.toggle() }
                }
            }
            if settings {
                preferences
            } else {
                if !compact {
                    HStack {
                        VStack(alignment:.leading,spacing:6) {
                            Text(mixer.paused ? "PAUSED":"OUTPUT").font(.caption2.weight(.bold)).tracking(1.4).foregroundStyle(ice)
                            Text(mixer.output.isEmpty ? "System default" : mixer.output).font(.headline).lineLimit(1)
                                .help(mixer.output)
                        }
                        Spacer(minLength:0)
                        Field(color:ice,intensity:reduced ? 0:CGFloat(mixer.levels.values.max() ?? 0))
                            .frame(width:136,height:57)
                    }.padding(.horizontal,13).padding(.vertical,4)
                    .background(LinearGradient(colors:[ice.opacity(0.12),lilac.opacity(0.09)],startPoint:.leading,endPoint:.trailing),in:RoundedRectangle(cornerRadius:16))
                }
                if !mixer.warning.isEmpty {
                    Text(mixer.warning).font(.callout).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
                }
                HStack {
                    Text("Sources").font(.headline)
                    Spacer()
                    if mixer.solo != nil {
                        Button("Clear solo") { mixer.solo = nil; mixer.sync() }.buttonStyle(.plain).foregroundStyle(ice)
                    } else { Text("\(mixer.paused ? 0:mixer.selected.count) connected").foregroundStyle(.secondary).font(.caption) }
                }.padding(.horizontal,4)
                if mixer.apps.isEmpty {
                    VStack(spacing:7) {
                        Image(systemName:"waveform").font(.title2).foregroundStyle(ice)
                        Text("Play a song or start a game").font(.headline)
                        Text("Pick a source here to mix it.").foregroundStyle(.secondary)
                    }.padding(.vertical,20)
                } else {
                    if mixer.apps.count > 4 {
                        ScrollView { rows }.frame(height:330)
                    } else { rows }
                }
            }
        }.padding(15).frame(width:390)
        .background(LinearGradient(colors:[Color(red:0.08,green:0.12,blue:0.16).opacity(0.84),Color(red:0.08,green:0.075,blue:0.13).opacity(0.81)],startPoint:.topLeading,endPoint:.bottomTrailing))
        .preferredColorScheme(.dark).tint(ice)
    }
    var rows: some View {
        VStack(spacing:7) {
            ForEach(mixer.apps) { app in
                row(app).disabled(mixer.paused)
            }
        }
    }
    func row(_ app: Source) -> some View {
        let id = app.id, m = mixer.mix(id), linked = mixer.selected.contains(id)
        let tint = m.scene.tint
        return VStack(spacing:9) {
            HStack(spacing:7) {
                if let icon = app.icon { Image(nsImage:icon).resizable().frame(width:24,height:24) }
                else { Image(systemName:"waveform").frame(width:24) }
                Text(app.name).lineLimit(1).font(.system(size:13,weight:.medium)).help(app.name)
                Spacer(minLength:2)
                if linked {
                    Button(m.scene.name) { withAnimation(motion) { expanded = expanded == id ? nil : id } }
                        .buttonStyle(.plain).foregroundStyle(tint).font(.caption.bold())
                        .padding(.horizontal,9).padding(.vertical,5).background(tint.opacity(0.12),in:Capsule())
                    IconAction(glyph:"headphones",label:"Solo connected sources",active:mixer.solo==id) {
                        mixer.solo = mixer.solo==id ? nil:id; mixer.sync()
                    }
                }
                IconAction(glyph:linked ? "link":"plus",label:linked ? "Disconnect":"Connect to mixer",active:linked) {
                    withAnimation(motion) { mixer.toggle(id); expanded = linked ? nil:id }
                }
            }
            if linked {
                HStack(spacing:8) {
                    IconAction(glyph:m.mute ? "speaker.slash.fill":"speaker.wave.2",label:"Mute \(app.name)",active:m.mute) {
                        mixer.update(id) { $0.mute.toggle() }
                    }
                    Fader(value:binding(id,\.volume),range:0...1,tint:tint).accessibilityLabel("Volume")
                    Text(m.volume,format:.percent.precision(.fractionLength(0))).monospacedDigit().font(.caption).frame(width:36)
                    IconAction(glyph:"slider.horizontal.3",label:"Room settings",active:expanded==id) {
                        withAnimation(motion) { expanded = expanded==id ? nil:id }
                    }
                }
                GeometryReader { geo in
                    Capsule().fill(tint).frame(width:geo.size.width*CGFloat(min(1,mixer.levels[id] ?? 0)))
                }.frame(height:2).background(.white.opacity(0.07))
                if expanded==id {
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
                                    .background(tint.opacity(scene==m.scene ? 0.16:0.04),in:RoundedRectangle(cornerRadius:10))
                            }.buttonStyle(.plain)
                        }
                    }
                    Text(m.scene.hint).font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
                    if m.mode>=2 {
                        adjust("Depth",binding(id,\.depth),0...1)
                        adjust("Width",binding(id,\.width),0.7...1.3)
                    }
                }
            }
        }.padding(compact ? 7:11).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:15))
        .overlay(RoundedRectangle(cornerRadius:15).stroke(tint.opacity(expanded==id && linked ? 0.34:0.06)))
    }
    func binding(_ id:String,_ key:WritableKeyPath<Mix,Double>)->Binding<Double> {
        Binding(get:{mixer.mix(id)[keyPath:key]},set:{ v in mixer.update(id) { $0[keyPath:key] = v } })
    }
    func adjust(_ name:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View {
        HStack {
            Text(name).frame(width:50,alignment:.leading)
            Fader(value:value,range:range,tint:lilac).accessibilityLabel(name)
            Text(value.wrappedValue,format:.percent.precision(.fractionLength(0))).monospacedDigit().frame(width:38)
        }.font(.caption)
    }
    var preferences: some View {
        VStack(alignment:.leading,spacing:14) {
            Toggle("Compact mixer",isOn:$compact).toggleStyle(.switch)
            Divider()
            Text("Game + music").font(.headline)
            Text("Connect both apps with +. Choose Arena for a game with headphone audio and Studio for music. Lower music until footsteps are easy to follow.")
            Text("Depth adds short reflections. Width moves stereo details outward. Solo affects connected sources only.")
            Text("Arcveil remembers your mix. Connect sources again after relaunch. Audio stays on this Mac.")
            Divider()
            HStack {
                Text("Arcveil 0.1 · sl33py_builds").font(.caption)
                Spacer()
                Link("GitHub",destination:URL(string:"https://github.com/Sl33pyJ/Arcveil")!)
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
        }.foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
}
