import SwiftUI

struct Fader: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let tint: Color
    var step: Double = 0.01
    var percentage = true
    var fixedTint = false
    var pulse:Double = 0
    var volumeTrack = false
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
            let energy = min(1,max(0,pulse))
            let blue = palette.theme == .ember ? palette.second : Color(red:0.21,green:0.47,blue:1)
            let beam = volumeTrack ? palette.overrides[.meter] == nil ? light:palette[.meter] : light
            let start = volumeTrack && palette.overrides[.slider] == nil ? blue : fixedTint ? tint.opacity(0.65):palette.overrides[.slider] == nil ? palette.second:light.opacity(0.6)
            let alpha = bloom ? strength*(hovering || dragging ? 1:0.40+energy*0.60) : 0
            ZStack(alignment:.leading) {
                Capsule().fill(.white.opacity(0.16)).frame(height:thickness)
                Capsule().fill(LinearGradient(colors:[start,light],startPoint:.leading,endPoint:.trailing))
                    .frame(width:x == 0 ? 0:x+knob/2,height:thickness+energy*1.5)
                    .shadow(color:light.opacity(min(1,alpha)),radius:2*spread)
                    .shadow(color:beam.opacity(min(1,alpha*(0.6+energy))),radius:(4+energy*3)*spread)
                    .overlay(alignment:.leading) {
                        if bloom && volumeTrack && x > 0 {
                            Capsule().fill(beam.opacity(energy*0.42)).frame(width:x+knob/2,height:thickness+energy*4).blur(radius:2.5)
                        }
                    }
                    .brightness(energy*0.16)
                    .frame(height:22)
                    .mask {
                        Capsule().fill(LinearGradient(colors:[.clear,.white,.white,.clear],
                                                     startPoint:.top,endPoint:.bottom))
                    }
                    .animation(animate && !reduced ? .linear(duration:0.042):nil,value:energy)
                Circle().fill(.white).frame(width:knob,height:knob)
                    .overlay(Circle().strokeBorder(light.opacity(0.65),lineWidth:1))
                    .scaleEffect(dragging && animate && !reduced ? 1.26:1)
                    .animation(animate && !reduced ? .snappy(duration:0.14):nil,value:dragging)
                    .background { if bloom && (hovering || dragging) { Halo(color:light,pressed:dragging) } }
                    .shadow(color:light.opacity(bloom ? 0.48:0),radius:4*spread)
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
