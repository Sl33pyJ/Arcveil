import SwiftUI

enum Part: String, CaseIterable {
    case strandA = "Strand A", strandB = "Strand B", glow = "Bloom", idle = "Resting"
    case base = "Background", glass = "Glass", text = "Text", icons = "Icons"
    case accent = "Accent", second = "Highlight", slider = "Sliders", meter = "Meters"
    case direct = "Direct", arena = "Arena", studio = "Studio", cinema = "Cinema"
}

struct Ink {
    var overrides: [Part:Int] = [:]
    let theme: Palette
    init(_ theme:Palette = .arc,_ code:String = "") {
        self.theme = theme
        for pair in code.split(separator:",") {
            let fields = pair.split(separator:"=")
            if fields.count == 2, let key = Part(rawValue:String(fields[0])),
               let value = Self.parse(String(fields[1])) { overrides[key] = value }
        }
    }
    static func parse(_ raw:String) -> Int? {
        let s = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        guard s.count == 6, s.allSatisfy({ $0.isHexDigit }) else { return nil }
        return Int(s,radix:16)
    }
    var code:String {
        Part.allCases.compactMap { part in
            overrides[part].map { part.rawValue+"="+String(format:"%06X",$0) }
        }.joined(separator:",")
    }
    func rgb(_ part:Part) -> Int {
        if let n = overrides[part] { return n }
        let (base,accent,second,warm) = theme.values
        switch part {
        case .base,.glass: return base
        case .text,.icons: return 0xffffff
        case .idle: return 0xe2e4e9
        case .strandA,.second,.studio,.slider: return second
        case .cinema: return warm
        default: return accent
        }
    }
    subscript(_ part:Part) -> Color { theme.color(rgb(part)) }
    var isLight:Bool {
        let n=rgb(.base)
        return Double(n>>16)*0.2126+Double((n>>8)&255)*0.7152+Double(n&255)*0.0722>140
    }
    var accent:Color { self[.accent] }
    var second:Color { self[.second] }
    var base:Color { self[.base] }
    func tint(_ scene:Scene) -> Color { self[[Part.direct,.arena,.studio,.cinema][scene.rawValue]] }
    var strands:[NSColor] { [.init(self[.strandA]),.init(self[.strandB]),.init(self[.glow]),.init(self[.idle])] }
}

extension EnvironmentValues {
    @Entry var ink = Ink()
}

// Keep editing in the panel. An external color well would dismiss the mixer.
struct InkEditor: View {
    let theme:Palette
    @Binding var code:String
    @Binding var enabled:Bool
    @Binding var editing:Bool
    @State private var part = Part.strandA
    @State private var hex = ""
    var ink: Ink { Ink(theme,code) }
    var value:Int { ink.rgb(part) }
    func update(_ n:Int?) {
        var next = ink
        next.overrides[part] = n
        code = next.code
        enabled = true
        hex = String(format:"%06X",next.rgb(part))
    }
    func channel(_ shift:Int) -> Binding<Double> {
        Binding(get:{ Double((value >> shift) & 255) },set:{ n in
            update((value & ~(255 << shift)) | (Int(n.rounded()) << shift))
        })
    }
    var body: some View {
        VStack(spacing:9) {
            HStack {
                Button { editing=false } label: { Label("Back",systemImage:"chevron.backward") }
                    .buttonStyle(Bloom(color:ink.accent)).font(.callout.weight(.semibold))
                Text("Custom colors").font(.headline)
                Info("Custom colors","Pick a part, then drag its red, green and blue sliders or apply a six-digit hex code. Changes save instantly. Choose a preset to return to its original colors.")
                Spacer()

            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:4),spacing:5) {
                ForEach(Part.allCases,id:\.self) { key in
                    Button { part = key; hex = String(format:"%06X",ink.rgb(key)) } label: {
                        VStack(spacing:3) {
                            Capsule().fill(ink[key]).frame(height:9)
                                .overlay(Capsule().stroke(.white.opacity(0.35)))
                            Text(key.rawValue).font(.system(size:10,weight:.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }.padding(5).background(ink[.text].opacity(key == part ? 0.18:0.045),in:RoundedRectangle(cornerRadius:7))
                        .overlay(RoundedRectangle(cornerRadius:7).stroke(ink[.text].opacity(key == part ? 0.85:0)))
                    }.buttonStyle(.plain).accessibilityAddTraits(key == part ? .isSelected:[])
                }
            }
            HStack {
                Text(part.rawValue).font(.headline)
                Spacer()
                Text("#").foregroundStyle(.secondary)
                TextField("RRGGBB",text:$hex).font(.body.monospaced()).frame(width:74)
                    .onSubmit { if let n = Ink.parse(hex) { update(n) } }
                Button("Apply") { update(Ink.parse(hex)) }.disabled(Ink.parse(hex) == nil)
            }
            ForEach([16,8,0],id:\.self) { shift in
                let name = shift == 16 ? "Red":shift == 8 ? "Green":"Blue"
                HStack {
                    Text(name).frame(width:42,alignment:.leading)
                    Fader(value:channel(shift),range:0...255,tint:shift == 16 ? .red:shift == 8 ? .green:.blue,step:1,percentage:false,fixedTint:true)
                        .accessibilityLabel(name)
                    Text(String((value >> shift) & 255)).monospacedDigit().frame(width:28)
                }
            }
            HStack {
                Button("Reset "+part.rawValue) { update(nil) }.disabled(ink.overrides[part] == nil)
                Spacer()
                Button(enabled ? "Use preset":"Use custom") { enabled.toggle() }
            }
        }.onAppear { hex = String(format:"%06X",value) }
        .padding(9).background(ink.base,in:RoundedRectangle(cornerRadius:12)).foregroundStyle(ink[.text])
    }
}
