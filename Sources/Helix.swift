import SwiftUI

enum Strand {
    static func angle(_ t:Double,_ phase:Double) -> Double { t*9.85-phase+0.54 }
    static func phase(_ now:Double) -> Double { (now*1.8).truncatingRemainder(dividingBy:2 * .pi) }
    static func light(_ t:Double,_ age:Double) -> Double { max(0,1-abs(age*2.7-0.1-t)*5) }
}

struct Helix: View {
    let color:Color
    let secondary:Color
    let level:CGFloat
    let pulse:Int
    let glow:Bool
    let moves:Bool
    @State private var hit = -100.0
    @State private var turning = false
    @State private var sweeping = false
    @State private var restingPhase = 0.0

    private var active:Bool { moves && level > 0.0005 }
    var body: some View {
        TimelineView(.animation(minimumInterval:1.0/60,paused:(!turning && !sweeping) || !moves)) { _ in
            let now = ProcessInfo.processInfo.systemUptime
            let phase = turning && moves ? Strand.phase(now) : restingPhase
            let age = moves ? now-hit : 100
            HelixFrame(color:color,secondary:secondary,phase:phase,age:age,
                       power:moves ? min(1,sqrt(level)):0.32,glow:glow)
                .animation(moves ? .linear(duration:0.065):nil,value:level)
        }
        .onChange(of:pulse) {
            guard moves else { return }
            hit = ProcessInfo.processInfo.systemUptime
            sweeping = true
        }
        .task(id:hit) {
            guard sweeping else { return }
            try? await Task.sleep(for:.milliseconds(470))
            if !Task.isCancelled { sweeping = false }
        }
        .task(id:active) {
            if active {
                if !turning { turning = true }
            } else if turning {
                if moves { try? await Task.sleep(for:.milliseconds(520)) }
                guard !Task.isCancelled else { return }
                restingPhase = Strand.phase(ProcessInfo.processInfo.systemUptime)
                turning = false
            }
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct HelixFrame: View, Animatable {
    let color:Color
    let secondary:Color
    let phase:Double
    let age:Double
    var power:CGFloat
    let glow:Bool
    var animatableData:CGFloat {
        get { power }
        set { power = newValue }
    }

    var body: some View {
        Canvas { context,size in
            let kick = exp(-max(0,age)*8)
            let radius = size.height*(0.255+0.052*power+0.065*kick)
            func point(_ t:Double,_ side:Double) -> CGPoint {
                let angle = Strand.angle(t,phase)
                return CGPoint(x:4+t*(size.width-8),y:size.height/2 + side*sin(angle)*radius)
            }
            let ink = GraphicsContext.Shading.linearGradient(
                Gradient(colors:[secondary.opacity(0.6),secondary,color,color.opacity(0.65)]),
                startPoint:.zero,endPoint:CGPoint(x:size.width,y:0))
            var rails = Path()
            var front = Path()
            for side in [-1.0,1.0] {
                for i in 0...84 {
                    let t = Double(i)/84
                    let p = point(t,side)
                    if i == 0 { rails.move(to:p) } else { rails.addLine(to:p) }
                    if i == 0 || cos(Strand.angle(t,phase))*side < 0 { front.move(to:p) }
                    else { front.addLine(to:p) }
                }
            }
            if glow {
                context.drawLayer { halo in
                    halo.addFilter(.blur(radius:3.4))
                    halo.opacity = 0.42+0.26*kick
                    halo.stroke(rails,with:ink,lineWidth:3.6)
                }
            }
            var ladder = Path()
            let count = max(6,Int(size.width/5))
            for i in 0...count {
                let t = Double(i)/Double(count)
                let a = point(t,1), b = point(t,-1)
                ladder.move(to:a)
                ladder.addLine(to:b)
                let light = Strand.light(t,age)
                let dot = 0.72+0.38*power+light*0.68
                for p in [a,b] {
                    let node = Path(ellipseIn:CGRect(x:p.x-dot,y:p.y-dot,width:dot*2,height:dot*2))
                    context.fill(node,with:ink)
                    if light > 0 {
                        context.fill(node,with:.color(.white.opacity(light*0.9)))
                        if glow {
                            context.fill(Path(ellipseIn:CGRect(x:p.x-5,y:p.y-5,width:10,height:10)),
                                with:.radialGradient(Gradient(colors:[color.opacity(light*0.46),.clear]),center:p,startRadius:0,endRadius:5))
                        }
                    }
                }
            }
            context.opacity = 0.56+0.20*kick
            context.stroke(ladder,with:ink,lineWidth:0.95)
            context.opacity = 0.80
            context.stroke(rails,with:ink,lineWidth:1.55)
            context.opacity = 1
            context.stroke(front,with:ink,style:StrokeStyle(lineWidth:2.15,lineCap:.round))
        }
    }
}
