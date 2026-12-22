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
        accents.removeAll { now-$0.start >= 0.94 }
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
            activeUntil = now+0.96
        }
    }

    private func level(at now:Double) -> Double {
        target + (previous-target)*exp(-max(0,now-last)/(target > previous ? 0.048:0.185))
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
    static func phase(_ now:Double) -> Double { (now*1.16).truncatingRemainder(dividingBy:2 * .pi) }
    // A soft attack and longer release keep close hits luminous without flashing.
    var impact:Double {
        var energy = 0.0
        for hit in accents {
            let age = max(0,now-hit.start)
            let shape = (1-exp(-age*48))*exp(-age*3.8)*1.32
            energy += shape*hit.strength*hit.strength
        }
        return min(1,energy)
    }
    var illumination:Double { min(1,impact*0.9+power*power*0.72) }

    func light(_ t:Double) -> Double {
        var energy = 0.0
        for accent in accents {
            let d = abs((now-accent.start)*1.55-0.12-t)/0.34
            if d < 1 { energy = max(energy,accent.strength*(1-d*d)*(1-d*d)) }
        }
        return energy
    }

    func draw(_ ctx:CGContext,size:CGSize,colors:[NSColor],glow:Bool,track:Bool = false,fullColor:Bool = false) {
        let small = size.width <= 34
        let kick = impact
        let lift = illumination
        let halo = track ? colors[0] : colors.count > 2 ? colors[2] : colors[1]
        let resting = colors.count > 3 ? colors[3].usingColorSpace(.sRGB) ?? .white : NSColor(srgbRed:0.89,green:0.89,blue:0.91,alpha:1)
        let swell = min(1,0.72*power+0.48*kick)
        let radius = track ? size.height*(0.115+0.235*swell) : size.height*(0.206+0.127*swell)
        let span = track ? size.width-4 : (size.width-4)*(0.84+0.16*swell)
        let mid = size.width/2
        let thickness = (track ? 1.3:small ? 1.85:2.05)
        func point(_ t:Double,_ side:Double) -> CGPoint {
            let wave = sin(t*(track ? span*0.128:9.85)-phase+0.54)
            return CGPoint(x:mid+(t-0.5)*span,y:size.height/2+side*wave*radius)
        }
        let steps = track ? max(84,Int(span)):small ? 40:84
        let rungs = CGMutablePath()
        let count = max(7,Int(size.width/(track ? 3.2:4.8)))
        for i in 0...count {
            let t = Double(i)/Double(count)
            rungs.move(to:point(t,1)); rungs.addLine(to:point(t,-1))
        }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        if glow && lift > 0.015 {
            let center = CGPoint(x:mid,y:size.height/2)
            let shine = halo.withAlphaComponent((track ? 0.18:0.86)*lift).cgColor
            let edge = halo.withAlphaComponent(0).cgColor
            if let gradient = CGGradient(colorsSpace:nil,colors:[shine,edge] as CFArray,locations:nil) {
                ctx.saveGState()
                ctx.translateBy(x:center.x,y:center.y)
                ctx.scaleBy(x:mid,y:size.height/2)
                ctx.drawRadialGradient(gradient,startCenter:.zero,startRadius:0.08,endCenter:.zero,endRadius:1,options:.drawsBeforeStartLocation)
                ctx.restoreGState()
            }
        }
        ctx.setLineWidth(track ? 0.7:small ? 0.75:0.95)
        ctx.setStrokeColor(resting.withAlphaComponent(0.44+0.31*swell).cgColor)
        ctx.addPath(rungs); ctx.strokePath()
        let space = CGColorSpace(name:CGColorSpace.sRGB)!
        for (index,side) in [1.0,-1.0].enumerated() {
            let path = CGMutablePath()
            path.move(to:point(0,side))
            for i in 1...steps { path.addLine(to:point(Double(i)/Double(steps),side)) }
            ctx.setStrokeColor(gray:0,alpha:small ? 0.46:0.24)
            ctx.setLineWidth(thickness+0.95)
            ctx.addPath(path); ctx.strokePath()
            let tint = track ? colors[0] : colors[index].usingColorSpace(.sRGB) ?? NSColor.white
            if !track && glow && lift > 0.025 {
                ctx.saveGState()
                ctx.setShadow(offset:.zero,blur:(small ? 3.2:7),color:halo.withAlphaComponent(lift).cgColor)
                ctx.setStrokeColor(tint.withAlphaComponent(0.5*lift).cgColor)
                ctx.setLineWidth(thickness+1.4)
                ctx.addPath(path); ctx.strokePath()
                ctx.restoreGState()
            }
            if track {
                ctx.setStrokeColor(tint.cgColor)
                ctx.setLineWidth(thickness+0.18*swell)
                ctx.addPath(path); ctx.strokePath()
                continue
            }
            let stops = 16
            var values = [CGFloat]()
            values.reserveCapacity((stops+1)*4)
            for i in 0...stops {
                let t = Double(i)/Double(stops)
                let wave = light(t)
                let flow = 0.5+0.5*cos(6.28*t-2*phase)
                let mix = fullColor ? 1 : min(1,0.65*lift+0.34*flow*power+1.35*wave)
                let shine = 0.12*lift+0.1*wave
                func channel(_ base:Double,_ color:Double) -> Double {
                    let value = base+(color-base)*mix
                    return value+(1-value)*shine
                }
                values.append(channel(resting.redComponent,tint.redComponent))
                values.append(channel(resting.greenComponent,tint.greenComponent))
                values.append(channel(resting.blueComponent,tint.blueComponent))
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
                let t = (now-accent.start)*1.55-0.12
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
    @Environment(\.ink) var palette
    let color:Color
    let secondary:Color
    let signal:StrandSignal
    let glow:Bool
    let moves:Bool
    var track = false
    var body: some View {
        let running = moves && signal.active(ProcessInfo.processInfo.systemUptime)
        TimelineView(.animation(minimumInterval:track ? 1.0/30:1.0/60,paused:!running)) { _ in
            let frame = running ? signal.frame(ProcessInfo.processInfo.systemUptime) : Strand()
            Canvas { context,size in
                context.withCGContext { frame.draw($0,size:size,colors:[NSColor(secondary),NSColor(color),NSColor(palette[.glow]),track ? NSColor(secondary):NSColor(palette[.idle])],glow:glow,track:track) }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
