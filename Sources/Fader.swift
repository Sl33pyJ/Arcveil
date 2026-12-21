import SwiftUI

struct Fader: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let tint: Color
    @AppStorage("palette") var palette = Palette.arc
    @AppStorage("bloom") var bloom = true
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.arcMotion) var animate
    @GestureState private var dragging = false
    @FocusState private var focused: Bool
    @State private var hovering = false
    var body: some View {
        GeometryReader { geo in
            let length = max(1,geo.size.width-12)
            let span = range.upperBound-range.lowerBound
            let x = length*(value-range.lowerBound)/span
            ZStack(alignment:.leading) {
                Capsule().fill(.white.opacity(0.13)).frame(height:4)
                Capsule().fill(LinearGradient(colors:[palette.second,tint,palette.accent],startPoint:.leading,endPoint:.trailing)).frame(width:x+6,height:4)
                Circle().fill(.white).frame(width:12,height:12)
                    .overlay(Circle().strokeBorder(tint.opacity(0.72),lineWidth:1.5))
                    .scaleEffect(dragging && animate && !reduced ? 1.26:1)
                    .animation(animate && !reduced ? .snappy(duration:0.14):nil,value:dragging)
                    .background { if bloom && (hovering || dragging) { Halo(color:tint,pressed:dragging) } }
                    .shadow(color:tint.opacity(bloom ? (hovering ? 0.7:0.22) : 0),radius:5)
                    .animation(animate && !reduced ? .easeOut(duration:0.17):nil,value:hovering)
                    .offset(x:x)
            }.frame(height:22).contentShape(Rectangle())
                .onHover { hovering = $0 }
                .gesture(DragGesture(minimumDistance:0).updating($dragging) { _,state,_ in state = true }.onChanged {
                    let f = max(0,min(1,($0.location.x-6)/length))
                    value = range.lowerBound + span*f
                })
        }.frame(height:22).focusable().focused($focused).focusEffectDisabled()
        .overlay(Capsule().strokeBorder(tint.opacity(focused ? 0.65:0),lineWidth:1).allowsHitTesting(false))
        .onKeyPress(.leftArrow) { value = max(range.lowerBound,value-0.01); return .handled }
        .onKeyPress(.rightArrow) { value = min(range.upperBound,value+0.01); return .handled }
        .accessibilityElement()
        .accessibilityValue(Text(value,format:.percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            value = max(range.lowerBound,min(range.upperBound,value+(direction == .increment ? 0.01 : -0.01)))
        }
    }
}
