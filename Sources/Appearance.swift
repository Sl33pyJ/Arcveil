import SwiftUI

enum Palette: String, CaseIterable {
    case arc = "Arcveil", gruv = "Gruvbox", mocha = "Catppuccin Mocha", nord = "Nord"
    case dracula = "Dracula", tokyo = "Tokyo Night", solar = "Solarized Dark", rose = "Rosé Pine"
    private var values: (Int,Int,Int,Int) {
        switch self {
        case .arc: (0x121827,0x63e8e3,0xb8a3ff,0xffba70)
        case .gruv: (0x282828,0xfabd2f,0xb8bb26,0xfe8019)
        case .mocha: (0x1e1e2e,0xcba6f7,0x89dceb,0xf5c2e7)
        case .nord: (0x2e3440,0x88c0d0,0xa3be8c,0xebcb8b)
        case .dracula: (0x282a36,0xbd93f9,0x50fa7b,0xff79c6)
        case .tokyo: (0x1a1b26,0x7aa2f7,0x9ece6a,0xff9e64)
        case .solar: (0x002b36,0x2aa198,0xb58900,0x6c71c4)
        case .rose: (0x191724,0xebbcba,0xc4a7e7,0xf6c177)
        }
    }
    private func color(_ rgb:Int) -> Color {
        Color(red:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255)
    }
    var base: Color { color(values.0) }
    var accent: Color { color(values.1) }
    var second: Color { color(values.2) }
    var warm: Color { color(values.3) }
    func tint(_ scene: Scene) -> Color { [accent,accent,second,warm][scene.rawValue] }
}

struct Glass: ViewModifier {
    var tint: Color
    var radius: CGFloat
    var enabled: Bool
    @Environment(\.accessibilityReduceTransparency) var solid
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        if !enabled { content }
        else if solid { content.background(Color(white:0.16),in:shape) }
        else if #available(macOS 26,*) {
            content.background { shape.fill(.clear).glassEffect(.clear.tint(tint),in:shape) }
        } else {
            content.background(.ultraThinMaterial,in:shape).background(tint,in:shape)
        }
    }
}

struct Swatches: View {
    @Binding var choice: Palette
    var body: some View {
        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:6) {
            ForEach(Palette.allCases,id:\.self) { p in
                Button { choice = p } label:{
                    HStack(spacing:6) {
                        HStack(spacing:-3) {
                            ForEach([p.accent,p.second,p.warm],id:\.self) { color in
                                Circle().fill(color).frame(width:10,height:10)
                            }
                        }
                        Text(p.rawValue).font(.system(size:11,weight:.medium)).lineLimit(1).minimumScaleFactor(0.9)
                        Spacer(minLength:0)
                        if choice==p { Image(systemName:"checkmark").font(.caption.bold()).foregroundStyle(p.accent) }
                    }.padding(9).background(p.base.opacity(0.85),in:RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(choice==p ? p.accent:.white.opacity(0.09)))
                }.buttonStyle(Bloom(color:p.accent)).accessibilityAddTraits(choice==p ? .isSelected:[])
            }
        }
    }
}

struct Backdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.material = .underWindowBackground
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView,context: Context) {}
}

extension EnvironmentValues {
    @Entry var arcMotion: Bool = true
}

struct Bloom: ButtonStyle {
    @AppStorage("bloom") var bloom = true
    let color: Color
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.arcMotion) var animate
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .shadow(color:color.opacity(bloom && configuration.isPressed ? 0.9:0),radius:8)
            .scaleEffect(configuration.isPressed && !reduced && animate ? 0.94:1)
            .animation(reduced || !animate ? nil:.snappy(duration:0.19),value:configuration.isPressed)
    }
}

private struct SwitchPress: ButtonStyle {
    let moves: Bool
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .scaleEffect(x:moves && configuration.isPressed ? 1.06:1,
                         y:moves && configuration.isPressed ? 0.86:1,anchor:.center)
            .animation(moves ? .snappy(duration:0.16):nil,value:configuration.isPressed)
    }
}

struct CompactSwitch: ToggleStyle {
    let tint: Color
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.arcMotion) var animate
    func makeBody(configuration:Configuration) -> some View {
        Button {
            withAnimation(reduced || !animate ? nil : .snappy(duration:0.18)) { configuration.isOn.toggle() }
        } label: {
            Capsule().fill(configuration.isOn ? tint : .gray).frame(width:34,height:20)
                .overlay(Circle().fill(.white).padding(2).offset(x:configuration.isOn ? 7:-7))
                .contentShape(Rectangle())
        }.buttonStyle(SwitchPress(moves:animate && !reduced))
            .frame(maxWidth:.infinity,alignment:.trailing)
            .accessibilityValue(configuration.isOn ? "On":"Off")
    }
}
