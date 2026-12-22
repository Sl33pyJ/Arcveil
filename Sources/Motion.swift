import SwiftUI

// Both pages sample one normalized radius. Reversing the transition closes
// the same circle back toward the gear instead of fading the page to black.
struct IrisMask: Shape {
    var progress: Double
    let outside: Bool
    let extent:CGFloat
    var animatableData:Double {
        get { progress }
        set { progress = newValue }
    }
    func path(in rect:CGRect) -> Path {
        var path = Path()
        if outside { path.addRect(rect) }
        let x = rect.maxX - 14
        let t = max(0,min(1,progress))
        let common = hypot(rect.width-14,min(540,extent))+2
        let extra = hypot(rect.width-14,extent)+2-common
        let radius = t*(common + extra*t*t*t*t)
        if radius > 0 {
            path.addEllipse(in:CGRect(x:x-radius,y:rect.minY-radius,width:2*radius,height:2*radius))
        }
        return path
    }
}
struct Aperture: ViewModifier {
    let fraction: Double
    let outside: Bool
    let extent:CGFloat
    func body(content:Content)->some View {
        content.clipShape(IrisMask(progress:fraction,outside:outside,extent:extent),style:FillStyle(eoFill:true))
    }
}
extension AnyTransition {
    static func iris(outside:Bool,extent:CGFloat)->AnyTransition {
        .modifier(active:Aperture(fraction:outside ? 1:0,outside:outside,extent:extent),
                  identity:Aperture(fraction:outside ? 0:1,outside:outside,extent:extent))
    }
}

// Independently interpolate the leading and trailing edges. The faster
// edge swaps on direction changes, including during an unfinished move.
struct StretchSelection:View {
    let index:Int
    let tint:Color
    let moves:Bool
    @State private var previous:Int?
    var body:some View {
        GeometryReader { geo in
            let stride = (geo.size.width+4)/4
            let forward = index >= (previous ?? index)
            let fast:Animation? = moves ? .timingCurve(0.22,0.65,0.24,1,duration:0.285):nil
            let slow:Animation? = moves ? .timingCurve(0.29,0.46,0.24,1,duration:0.35):nil
            RoundedRectangle(cornerRadius:10,style:.continuous)
                .fill(tint.opacity(0.17))
                .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(tint.opacity(0.4)))
                .animation(forward ? slow:fast) { content in
                    content.padding(.leading,stride*Double(index))
                }
                .animation(forward ? fast:slow) { content in
                    content.padding(.trailing,stride*Double(3-index))
                }
        }
        .allowsHitTesting(false)
        .onAppear { previous=index }
        .onChange(of:index) { _,next in previous=next }
    }
}
