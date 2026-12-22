import SwiftUI

struct Fader: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let tint: Color
    var step: Double = 0.01
    var percentage = true
    var fixedTint = false
    private var thickness:Double { 2.25 }
    private var knob:Double { 10 }
    private var strength:Double { 1 }
    private var spread:Double { 1 }
    @Environment(\.ink) var palette
    @AppStorage("bloom") var bloom = true
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.arcMotion) var animate
    @GestureState private var dragging = false
    @FocusState private var focused: Bool
    @State private var hovering = false
    var body: some View {
        GeometryReader { geo in
            let length = max(1,geo.size.width-knob)
            let span = range.upperBound-range.lowerBound
            let x = length*min(1,max(0,(value-range.lowerBound)/span))
            let light = fixedTint ? tint:palette.overrides[.slider] == nil ? palette.accent:palette[.slider]
            let start = fixedTint ? tint.opacity(0.65):palette.overrides[.slider] == nil ? palette.second:light.opacity(0.6)
            let alpha = bloom ? strength*(hovering || dragging ? 0.92:0.68) : 0
            ZStack(alignment:.leading) {
                Capsule().fill(.white.opacity(0.16)).frame(height:thickness)
                Capsule().fill(LinearGradient(colors:[start,light],startPoint:.leading,endPoint:.trailing))
                    .frame(width:x+knob/2,height:thickness)
                    .shadow(color:light.opacity(min(1,alpha)),radius:2*spread)
                    .shadow(color:light.opacity(min(1,alpha*0.68)),radius:5*spread)
                Circle().fill(.white).frame(width:knob,height:knob)
                    .overlay(Circle().strokeBorder(light.opacity(0.65),lineWidth:1))
                    .scaleEffect(dragging && animate && !reduced ? 1.26:1)
                    .animation(animate && !reduced ? .snappy(duration:0.14):nil,value:dragging)
                    .background { if bloom && (hovering || dragging) { Halo(color:light,pressed:dragging) } }
                    .shadow(color:light.opacity(min(1,alpha)),radius:4*spread)
                    .animation(animate && !reduced ? .easeOut(duration:0.17):nil,value:hovering)
                    .offset(x:x)
            }.frame(height:22).contentShape(Rectangle())
                .onHover { hovering = $0 }
                .gesture(DragGesture(minimumDistance:0).updating($dragging) { _,state,_ in state = true }.onChanged {
                    let f = max(0,min(1,($0.location.x-knob/2)/length))
                    value = range.lowerBound + span*f
                })
        }.frame(height:22).focusable().focused($focused).focusEffectDisabled()
        .overlay(Capsule().strokeBorder(tint.opacity(focused ? 0.65:0),lineWidth:1).allowsHitTesting(false))
        .onKeyPress(.leftArrow) { value = max(range.lowerBound,value-step); return .handled }
        .onKeyPress(.rightArrow) { value = min(range.upperBound,value+step); return .handled }
        .accessibilityElement()
        .accessibilityValue(percentage ? Text(value,format:.percent.precision(.fractionLength(0))) : Text(value,format:.number.precision(.fractionLength(0...2))))
        .accessibilityAdjustableAction { direction in
            value = max(range.lowerBound,min(range.upperBound,value+(direction == .increment ? step : -step)))
        }
    }
}
