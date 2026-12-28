import SwiftUI

enum Palette: String, CaseIterable {
    case neon = "Neon Drift"
    case arc = "Arcveil", gruv = "Gruvbox", mocha = "Catppuccin Mocha", nord = "Nord"
    case dracula = "Dracula", tokyo = "Tokyo Night", solar = "Solarized Dark", rose = "Rosé Pine", ember = "Ember"
    var values: (Int,Int,Int,Int) {
        switch self {
        case .neon: (0x0b1026,0x52dfff,0xff58ae,0xffda62)
        case .arc: (0x121827,0x63e8e3,0xb8a3ff,0xffba70)
        case .gruv: (0x282828,0xfabd2f,0xb8bb26,0xfe8019)
        case .mocha: (0x1e1e2e,0xcba6f7,0x89dceb,0xf5c2e7)
        case .nord: (0x2e3440,0x88c0d0,0xa3be8c,0xebcb8b)
        case .dracula: (0x282a36,0xbd93f9,0x50fa7b,0xff79c6)
        case .tokyo: (0x1a1b26,0x7aa2f7,0x9ece6a,0xff9e64)
        case .solar: (0x002b36,0x2aa198,0xb58900,0x6c71c4)
        case .ember: (0x0d0c0b,0xff842f,0xff5020,0xffcd86)
        case .rose: (0x191724,0xebbcba,0xc4a7e7,0xf6c177)
        }
    }
    func color(_ rgb:Int) -> Color {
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
    @Environment(\.ink) var palette
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        if !enabled { content }
        else if solid { content.background(palette.base,in:shape) }
        else {
            #if compiler(>=6.2)
            if #available(macOS 26,*) {
                content.background { shape.fill(.clear).glassEffect(.clear.tint(tint),in:shape) }
            } else {
                content.background(.ultraThinMaterial,in:shape).background(tint,in:shape)
            }
            #else
            content.background(.ultraThinMaterial,in:shape).background(tint,in:shape)
            #endif
        }
    }
}

struct Swatches: View {
    @Binding var choice: Palette
    @Binding var custom: Bool
    var body: some View {
        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:6) {
            ForEach(Palette.allCases,id:\.self) { p in
                Button { choice = p; custom = false } label:{
                    HStack(spacing:6) {
                        HStack(spacing:-3) {
                            ForEach([p.accent,p.second,p.warm],id:\.self) { color in
                                Circle().fill(color).frame(width:10,height:10)
                            }
                        }
                        Text(p.rawValue).foregroundStyle(.white).font(.system(size:11,weight:.medium)).lineLimit(1).minimumScaleFactor(0.9)
                        Spacer(minLength:0)
                        if !custom && choice==p { Image(systemName:"checkmark").font(.caption.bold()).foregroundStyle(p.accent) }
                    }.padding(9).background(p.base.opacity(0.85),in:RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(!custom && choice==p ? p.accent.opacity(0.54):.white.opacity(0.045)))
                }.buttonStyle(Bloom(color:p.accent)).accessibilityAddTraits(!custom && choice==p ? .isSelected:[])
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

// A single stationary texture keeps the light soft without flicker or a rendering timer.
struct Grain: View {
    private static let tile: CGImage = {
        var seed: UInt32 = 92831
        let pixels = (0..<16384).map { _ -> UInt8 in
            seed = seed &* 1664525 &+ 1013904223
            return UInt8(seed >> 24)
        }
        let source = CGDataProvider(data:Data(pixels) as CFData)!
        return CGImage(width:128,height:128,bitsPerComponent:8,bitsPerPixel:8,bytesPerRow:128,
                       space:CGColorSpaceCreateDeviceGray(),bitmapInfo:[],provider:source,
                       decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
    }()
    var body: some View {
        Image(decorative:Self.tile,scale:2).resizable(resizingMode:.tile)
            .interpolation(.none).allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct Halo: View {
    let color:Color
    var pressed:Bool
    var body: some View {
        RoundedRectangle(cornerRadius:14,style:.continuous)
            .fill(color.opacity(pressed ? 0.30:0.16))
            .blur(radius:8)
            .overlay {
                Grain().opacity(0.055).mask(RoundedRectangle(cornerRadius:14).blur(radius:6))
            }
            .padding(-4).allowsHitTesting(false)
    }
}

private struct LitControl: ViewModifier {
    let color: Color
    let pressed: Bool
    var isSwitch: Bool
    @State private var hovering = false
    @AppStorage("bloom") var bloom = true
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.arcMotion) var animate
    @Environment(\.isEnabled) var enabled
    func body(content: Content) -> some View {
        let moves = animate && !reduced
        let lit = enabled && bloom && (hovering || pressed)
        content
            .background { if lit { Halo(color:color,pressed:pressed).transition(.opacity) } }
            .shadow(color:color.opacity(lit ? (pressed ? 0.54:0.29):0),radius:5)
            .brightness(lit ? (pressed ? 0.09:0.045):0)
            .scaleEffect(x:moves && pressed ? (isSwitch ? 1.055:0.97):1,
                         y:moves && pressed ? (isSwitch ? 0.89:0.97):1)
            .animation(moves ? .easeOut(duration:hovering ? 0.145:0.23):nil,value:hovering)
            .animation(moves ? .snappy(duration:pressed ? 0.10:0.24,extraBounce:0):nil,value:pressed)
            .onHover { hovering = $0 }
    }
}

struct Bloom: ButtonStyle {
    let color: Color
    var isSwitch = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.modifier(LitControl(color:color,pressed:configuration.isPressed,isSwitch:isSwitch))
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
        }.buttonStyle(Bloom(color:tint,isSwitch:true))
            .frame(maxWidth:.infinity,alignment:.trailing)
            .accessibilityValue(configuration.isOn ? "On":"Off")
    }
}


// The moving mask reveals the next page from the toolbar without scaling text.
private struct Unroll: ViewModifier, Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { geo in
                let h = geo.size.height
                let edge = (h + 22) * progress
                VStack(spacing:0) {
                    Rectangle().frame(height:max(0,edge-22))
                    LinearGradient(colors:[.white,.clear],startPoint:.top,endPoint:.bottom)
                        .frame(height:22)
                }.offset(y:min(0,edge-22))
            }
        }
    }
}

extension AnyTransition {
    static var unroll: AnyTransition {
        .modifier(active:Unroll(progress:0),identity:Unroll(progress:1))
    }
}


struct TraceBorder: View {
    let radius:CGFloat
    let first:Color
    let second:Color
    var body: some View {
        RoundedRectangle(cornerRadius:radius,style:.continuous).strokeBorder(
            LinearGradient(colors:[first.opacity(0.22),.white.opacity(0.045),second.opacity(0.16)],
                           startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8)
            .allowsHitTesting(false)
    }
}

struct DotField: View {
    let color:Color
    var body: some View {
        Canvas { context,size in
            var dots = Path()
            for y in stride(from:4.0,to:size.height,by:7) {
                for x in stride(from:4.0,to:size.width,by:7) {
                    dots.addEllipse(in:CGRect(x:x,y:y,width:1,height:1))
                }
            }
            context.fill(dots,with:.color(color.opacity(0.27)))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Measure at the available height even when the hosting window is mid-resize.
struct HeightBudget: Layout {
    let limit: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(.init(width:proposal.width,height:limit))
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        subviews[0].place(at:bounds.origin,anchor:.topLeading,proposal:.init(width:bounds.width,height:limit))
    }
}

struct FittedPage<Content:View>:View {
    let limit:CGFloat
    @ViewBuilder var content:()->Content
    var body:some View {
        HeightBudget(limit:limit) {
            ViewThatFits(in:.vertical) {
                content().fixedSize(horizontal:false,vertical:true)
                ScrollView(.vertical) { content().padding(.trailing,10) }
                    .scrollIndicators(.visible,axes:.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height:limit)
            }
        }
    }
}
