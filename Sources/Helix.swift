import SwiftUI

// A single clock for the status item, mixer, and Settings. Sample only on the main thread.
struct StrandSignal {
    struct Accent {
        let start:Double
        let strength:Double
    }
    private(set) var accents = [Accent]()
    private var last = -100.0
    private var previous = 0.0
    private var target = 0.0
    private var origin = 0.0
    private var activeUntil = -100.0

    mutating func sample(_ peak:Double, attack:Double, at now:Double) {
        let running = activeUntil > now
        previous = running ? level(at:now) : 0
        target = peak > 0.0005 ? min(1,sqrt(peak)*1.25) : 0
        last = now
        accents.removeAll { now-$0.start >= 0.52 }
        if attack > 0 {
            let strength = min(1,0.22+sqrt(attack)*1.12)
            if let recent = accents.last, now-recent.start < 0.08 {
                accents[accents.count-1] = Accent(start:recent.start,strength:max(recent.strength,strength))
            } else {
                accents.append(Accent(start:now,strength:strength))
            }
        }
        if target > 0 || attack > 0 {
            if !running { origin = now }
            activeUntil = now+0.55
        }
    }

    private func level(at now:Double) -> Double {
        target + (previous-target)*exp(-max(0,now-last)/(target > previous ? 0.035:0.115))
    }
    func active(_ now:Double) -> Bool { now < activeUntil }
    func frame(_ now:Double) -> Strand {
        guard active(now) else { return Strand() }
        let release = min(1,(activeUntil-now)/0.28)
        // Freeze the return direction before fading, even across a full turn.
        let angle = Strand.phase(min(now,activeUntil-0.28)-origin)
        let ease = release*release*(3-2*release)
        return Strand(phase:0.54+atan2(sin(angle),cos(angle))*ease,
                      power:level(at:now)*ease,now:now,accents:accents)
    }
}

struct Strand {
    var phase = 0.54
    var power = 0.0
    var now = 0.0
    var accents = [StrandSignal.Accent]()
    static func phase(_ now:Double) -> Double { (now*1.8).truncatingRemainder(dividingBy:2 * .pi) }
    func light(_ t:Double) -> Double {
        var energy = 0.0
        for accent in accents {
            let d = abs((now-accent.start)*2.65-0.08-t)/0.29
            if d < 1 { energy = max(energy,accent.strength*(1-d*d)*(1-d*d)) }
        }
        return energy
    }

    func draw(_ ctx:CGContext,size:CGSize,colors:[NSColor],glow:Bool,fullColor:Bool = false) {
        let small = size.width <= 34
        let kick = accents.reduce(0.0) { max($0,$1.strength*exp(-8*(now-$1.start))) }
        let swell = min(1,0.72*power+0.48*kick)
        let radius = size.height*(0.206+0.127*swell)
        let span = (size.width-4)*(0.84+0.16*swell)
        let mid = size.width/2
        let thickness = small ? 1.85:2.05
        func point(_ t:Double,_ side:Double) -> CGPoint {
            let wave = sin(t*9.85-phase+0.54)
            return CGPoint(x:mid+(t-0.5)*span,y:size.height/2+side*wave*radius)
        }
        let steps = small ? 40:84
        let rungs = CGMutablePath()
        let count = max(7,Int(span/4.5))
        for i in 0...count {
            let t = Double(i)/Double(count)
            rungs.move(to:point(t,1)); rungs.addLine(to:point(t,-1))
        }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(small ? 0.75:0.95)
        ctx.setStrokeColor(gray:1,alpha:0.38+0.25*swell)
        ctx.addPath(rungs); ctx.strokePath()
        let space = CGColorSpace(name:CGColorSpace.sRGB)!
        for (index,side) in [1.0,-1.0].enumerated() {
            let path = CGMutablePath()
            path.move(to:point(0,side))
            for i in 1...steps { path.addLine(to:point(Double(i)/Double(steps),side)) }
            ctx.setStrokeColor(gray:0,alpha:small ? 0.46:0.24)
            ctx.setLineWidth(thickness+0.95)
            ctx.addPath(path); ctx.strokePath()
            let tint = colors[index].usingColorSpace(.sRGB) ?? NSColor.white
            let stops = 16
            var values = [CGFloat]()
            values.reserveCapacity((stops+1)*4)
            for i in 0...stops {
                let t = Double(i)/Double(stops)
                let wave = light(t)
                let flow = 0.5+0.5*cos(6.28*t-2*phase)
                let mix = fullColor ? 1 : min(1,(0.1+0.38*flow)*power*power+1.25*wave)
                let brightness = 0.87+0.13*max(power,wave)
                for component in [tint.redComponent,tint.greenComponent,tint.blueComponent] {
                    values.append(brightness*(1-mix)+component*mix)
                }
                values.append(fullColor ? 1 : min(1,0.80+0.2*power+0.38*wave))
            }
            guard let ink = CGGradient(colorSpace:space,colorComponents:values,locations:nil,count:stops+1) else { continue }
            func paint(_ width:Double,_ alpha:Double) {
                ctx.saveGState()
                ctx.setAlpha(alpha)
                ctx.setLineWidth(width)
                ctx.addPath(path); ctx.replacePathWithStrokedPath(); ctx.clip()
                ctx.drawLinearGradient(ink,start:CGPoint(x:mid-span/2,y:0),end:CGPoint(x:mid+span/2,y:0),
                                       options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                ctx.restoreGState()
            }
            if glow && (swell > 0.01 || fullColor) { paint(thickness+2,fullColor ? 0.18:0.22*swell) }
            paint(thickness+0.25*swell,1)
            for accent in accents {
                let t = (now-accent.start)*2.65-0.08
                guard (0...1).contains(t) else { continue }
                let p = point(t,side)
                let r = (small ? 1.25:1.75)*accent.strength
                ctx.saveGState()
                if glow { ctx.setShadow(offset:.zero,blur:small ? 2:5,color:tint.cgColor) }
                ctx.setFillColor(gray:1,alpha:accent.strength)
                ctx.fillEllipse(in:CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r))
                ctx.restoreGState()
            }
        }
    }
}

struct Helix: View {
    let color:Color
    let secondary:Color
    let signal:StrandSignal
    let glow:Bool
    let moves:Bool
    var body: some View {
        let running = moves && signal.active(ProcessInfo.processInfo.systemUptime)
        TimelineView(.animation(minimumInterval:1.0/60,paused:!running)) { _ in
            let frame = running ? signal.frame(ProcessInfo.processInfo.systemUptime) : Strand()
            Canvas { context,size in
                context.withCGContext { frame.draw($0,size:size,colors:[NSColor(secondary),NSColor(color)],glow:glow) }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
