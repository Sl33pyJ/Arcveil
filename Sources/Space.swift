import Foundation
import Accelerate
import Synchronization

enum Scene: Int, CaseIterable {
    case direct, arena, studio, cinema
    var name: String { ["Direct","Native","Studio","Room"][rawValue] }
    var glyph: String { ["power","headphones","music.note","film"][rawValue] }
    var hint: String {
        ["Original stereo with mixer volume.", "Preserves timing and existing spatial cues.",
         "Virtual front speakers with fitted headphone filters.", "Fitted headphone filters in a deeper room."][rawValue]
    }
}

struct Mix: Codable, Equatable {
    var mode = 0
    var volume = 0.75
    var depth = 0.5
    var width = 1.0
    var mute = false
    var tuning:SpatialTune?
    var studioTuning:SpatialTune?
    var roomTuning:SpatialTune?
    var inputDevice:String?
    var stereoFallback:Bool?
    var outputDevice:String?
    var sideFirst:Bool?
    mutating func selectScene(_ next:Int) {
        guard next != mode else{return}
        if mode==2 {studioTuning=tuning}
        if mode==3 {roomTuning=tuning}
        mode=next
        if next==2 {tuning=studioTuning}
        if next==3 {tuning=roomTuning}
    }
    func capture(onSelectedInput:Bool)->Mix {
        var result=self
        if inputDevice != nil && !onSelectedInput && stereoFallback != false {result.inputDevice=nil}
        return result
    }
    var spatialTune:SpatialTune { tuning?.normalized ?? (mode==3 ? .room:.fitted) }
    var scene: Scene { Scene(rawValue: mode) ?? .direct }
    func processing(bypass:Bool)->Mix { var copy=self; if bypass && copy.mode>=2 {copy.mode=0}; return copy }
    func packed(silent: Bool) -> UInt64 {
        func q(_ x: Double) -> UInt64 { UInt64((max(0,min(1.5,x))*1000).rounded()) }
        return UInt64(scene.rawValue) | q(silent || mute ? 0 : volume)<<4 | q(depth)<<16 | q(width)<<28
    }
}

// One renderer per source. Only the Core Audio callback touches the delay lines.
final class Space: @unchecked Sendable {
    let controls: Atomic<UInt64>
    var probe: SignalProbe?
    var multichannelProbe:MultichannelProbe?
    let peak = Atomic<UInt32>(0)
    // Keep brief attacks between UI meter samples. Audio is never modified.
    let attack = Atomic<UInt32>(0)
    private var reference: Float = 0
    private var cooldown = 0
    private let sampleRate:Float
    let blocks = Atomic<Int>(0)
    let channelActivity = Atomic<UInt32>(0)
    let incompatible = Atomic<Bool>(false)
    private var limiting: Float = 1
    let head:HeadRenderer
    private let smooth:Float
    private var gain:Float,blend:Float
    private var wasSpatial=false, drainFrames=0
    init(rate: Double, mix: Mix, silent: Bool = false) {
        sampleRate = Float(rate)
        let start = mix.packed(silent: silent)
        controls = Atomic(start)
        gain = Float((start>>4)&4095)/1000
        head=HeadRenderer(rate:rate,tune:mix.mode>=2 ? mix.spatialTune:nil)
        blend=mix.mode>=2 && head.ready ? 1:0
        smooth=Float(1-exp(-1/(0.008*rate)))
    }
    func updateSpatial(_ mix:Mix){if mix.mode>=2{head.request(mix.spatialTune)}}

    func render(_ input: UnsafePointer<Float>, _ output: UnsafeMutablePointer<Float>, _ count: Int, channels:Int = 2, sideFirst:Bool = false) {
        let word = controls.load(ordering: .relaxed)
        let mode = word & 15
        let spatial = mode >= 2
        let level = Float((word>>4)&4095)/1000
        let target:Float=spatial && head.ready ? 1:0
        if wasSpatial && !spatial {drainFrames=Int(sampleRate*2)}
        wasSpatial=spatial
        var maxPeak: Float = 0
        var activity:UInt32=0
        for i in 0..<count {
            let l = input[channels*i].isFinite ? max(-8,min(8,input[channels*i])) : 0
            let r = input[channels*i+1].isFinite ? max(-8,min(8,input[channels*i+1])) : 0
            if abs(l)>0.0001{activity |= 1};if abs(r)>0.0001{activity |= 2}
            if channels>=8 {for c in 0..<8 where abs(input[channels*i+c])>0.0001 {activity |= 1 << c}}
            let surround=channels>=8
            let dry=surround ? head.downmix(input+channels*i,sideFirst:sideFirst):(l,r)
            gain += smooth*(level-gain)
            if abs(level-gain)<max(0.00004, Float.ulpOfOne/smooth) { gain = level }
            var a = dry.0, b = dry.1
            blend += smooth*(target-blend)
            if abs(target-blend)<max(0.00005,Float.ulpOfOne/smooth){blend=target}
            if blend>0 {
                let rendered=surround ? head.multichannel(input+channels*i,sideFirst:sideFirst):head.frame(l,r)
                a += (rendered.0-a)*blend;b += (rendered.1-b)*blend
            }
            if blend==0 && drainFrames>0 {head.drain();drainFrames-=1}
            a *= gain; b *= gain
            let magnitude = max(abs(a),abs(b))
            // Linked peak protection avoids shifting the stereo image. Smooth recovery
            // prevents repeated clipping of individual peaks in the room modes.
            let ceiling: Float = spatial ? 0.96 : 1
            let required: Float = magnitude > ceiling ? ceiling/magnitude : 1
            limiting = spatial ? min(required,limiting + smooth*0.2*(1-limiting)) : required
            if required == 1 && limiting > 1-max(0.00005,Float.ulpOfOne*5/smooth) { limiting = 1 }
            let trim = limiting
            output[2*i] = a*trim; output[2*i+1] = b*trim
            maxPeak = max(maxPeak,magnitude*trim)
        }
        if channels==2 {probe?.measure(input,output,count)}
        else if channels>=8 {multichannelProbe?.measure(input,output,count,channels)}
        peak.store(maxPeak.bitPattern, ordering: .relaxed)
        cooldown = max(0,cooldown-count)
        if cooldown == 0 && maxPeak > max(0.008,reference*1.65) {
            attack.store(maxPeak.bitPattern,ordering:.relaxed)
            cooldown = Int(sampleRate*0.145)
        }
        let response:Float = maxPeak > reference ? 0.045 : 0.22
        reference += min(1,Float(count)/(sampleRate*response))*(maxPeak-reference)
        channelActivity.store(activity,ordering:.relaxed)
        blocks.wrappingAdd(1, ordering: .relaxed)
    }
}

final class SignalProbe: @unchecked Sendable {
    private let inputPower = Atomic<Int64>(0), change = Atomic<Int64>(0), frames = Atomic<Int64>(0)
    func totals() -> (Int64,Int64,Int64) {
        (inputPower.load(ordering:.relaxed), change.load(ordering:.relaxed), frames.load(ordering:.relaxed))
    }
    func measure(_ input:UnsafePointer<Float>,_ output:UnsafePointer<Float>,_ count:Int) {
        var energy: Float = 0, difference: Float = 0
        for i in 0..<(count*2) {
            let value = input[i].isFinite ? max(-8,min(8,input[i])) : 0
            let delta = output[i]-value
            energy += value*value
            difference += delta*delta
        }
        inputPower.wrappingAdd(Int64(energy*1e9),ordering:.relaxed)
        change.wrappingAdd(Int64(difference*1e9),ordering:.relaxed)
        frames.wrappingAdd(Int64(count),ordering:.relaxed)
    }
}

final class EnergyCell:@unchecked Sendable {let value=Atomic<Int64>(0)}
final class MultichannelProbe:@unchecked Sendable {
    let extra=(0..<8).map{_ in EnergyCell()}
    let input=(0..<8).map{_ in EnergyCell()},output=(0..<2).map{_ in EnergyCell()}
    let frames=Atomic<Int>(0)
    func measure(_ source:UnsafePointer<Float>,_ target:UnsafePointer<Float>,_ count:Int,_ channels:Int){
        for c in 0..<8 {
            var sum:Float=0
            for i in 0..<count {let v=source[i*channels+c];if v.isFinite{sum+=v*v}}
            input[c].value.wrappingAdd(Int64(sum*1e9),ordering:.relaxed)
        }
        if channels>8 {for c in 8..<min(16,channels) {
            var sum:Float=0
            for i in 0..<count {let v=source[i*channels+c];if v.isFinite{sum+=v*v}}
            extra[c-8].value.wrappingAdd(Int64(sum*1e9),ordering:.relaxed)
        }}
        for c in 0..<2 {
            var sum:Float=0
            for i in 0..<count {let v=target[i*2+c];if v.isFinite{sum+=v*v}}
            output[c].value.wrappingAdd(Int64(sum*1e9),ordering:.relaxed)
        }
        frames.wrappingAdd(count,ordering:.relaxed)
    }
    func totals()->[Int64]{(input+output).map{$0.value.load(ordering:.relaxed)}}
}
