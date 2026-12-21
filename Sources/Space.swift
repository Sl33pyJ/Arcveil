import Foundation
import Accelerate
import Synchronization

enum Scene: Int, CaseIterable {
    case direct, arena, studio, cinema
    var name: String { ["Direct","Arena","Studio","Cinema"][rawValue] }
    var glyph: String { ["power","gamecontroller","music.note","film"][rawValue] }
    var hint: String {
        ["Original stereo with mixer volume.", "Keeps game timing intact. Use in-game headphone audio.",
         "Short wall reflections with a focused vocal center.", "A deeper room with wider side reflections."][rawValue]
    }
}

struct Mix: Codable, Equatable {
    var mode = 0
    var volume = 0.75
    var depth = 0.5
    var width = 1.0
    var mute = false
    var scene: Scene { Scene(rawValue: mode) ?? .direct }
    func packed(silent: Bool) -> UInt64 {
        func q(_ x: Double) -> UInt64 { UInt64((max(0,min(1.5,x))*1000).rounded()) }
        return UInt64(scene.rawValue) | q(silent || mute ? 0 : volume)<<4 | q(depth)<<16 | q(width)<<28
    }
}

// One renderer per source. Only the Core Audio callback touches the delay lines.
final class Space: @unchecked Sendable {
    let controls: Atomic<UInt64>
    var probe: SignalProbe?
    let peak = Atomic<UInt32>(0)
    // Keep brief attacks between UI meter samples. Audio is never modified.
    let attack = Atomic<Bool>(false)
    let iconAttack = Atomic<Bool>(false)
    private var reference: Float = 0
    private var cooldown = 0
    private let sampleRate:Float
    let blocks = Atomic<Int>(0)
    let incompatible = Atomic<Bool>(false)
    private var limiting: Float = 1
    private let ring: UnsafeMutablePointer<Float>
    private let mask = 16383
    private let wall, back, ceiling, near: Int
    private let walls: [Reflection]
    private let smooth, low, high, shadow: Float
    private var cursor = 0
    private var bassL: Float = 0, bassR: Float = 0, upperL: Float = 0, upperR: Float = 0
    private var shadeL: Float = 0, shadeR: Float = 0
    private var gain: Float, room: Float = 0, spread: Float = 1, cross: Float = 0
    init(rate: Double, mix: Mix, silent: Bool = false) {
        sampleRate = Float(rate)
        let start = mix.packed(silent: silent)
        controls = Atomic(start)
        gain = Float((start>>4)&4095)/1000
        func delay(_ ms: Double) -> Int { max(1,Int((rate*ms/1000).rounded())) }
        walls = [EarData.a110,EarData.a145,EarData.a30].map { Reflection($0,rate) }
        near = delay(0.29)
        wall = delay(7.7)
        back = delay(17.3)
        ceiling = delay(12.1)
        func pole(_ f: Double) -> Float { Float(1-exp(-2 * Double.pi*f/rate)) }
        smooth = Float(1-exp(-1/(0.008*rate)))
        low = pole(230)
        high = pole(6200)
        shadow = pole(1350)
        ring = .allocate(capacity: 65536)
        ring.initialize(repeating: 0, count: 65536)
    }
    deinit { ring.deallocate() }

    func render(_ input: UnsafePointer<Float>, _ output: UnsafeMutablePointer<Float>, _ count: Int) {
        let word = controls.load(ordering: .relaxed)
        let mode = word & 15
        let spatial = mode >= 2
        let level = Float((word>>4)&4095)/1000
        let depth = spatial ? Float((word>>16)&4095)/1000 : 0
        let targetRoom: Float = depth * (mode == 3 ? 0.23 : 0.14)
        let targetSpread: Float = spatial ? Float((word>>28)&4095)/1000 + (mode == 3 ? 0.12 : 0) : 1
        let right = ring + 32768
        var maxPeak: Float = 0
        for i in 0..<count {
            let l = input[2*i].isFinite ? max(-8,min(8,input[2*i])) : 0
            let r = input[2*i+1].isFinite ? max(-8,min(8,input[2*i+1])) : 0
            gain += smooth*(level-gain)
            if abs(level-gain)<max(0.00004, Float.ulpOfOne/smooth) { gain = level }
            var a = l, b = r
            if spatial || room != 0 || cross != 0 || spread != 1 {
                room += smooth*(targetRoom-room)
                spread += smooth*(targetSpread-spread)
                cross += smooth*(depth*0.19-cross)
                // Float increments can round to zero before width reaches unity at high rates.
                if abs(spread-targetSpread) < max(0.00005, Float.ulpOfOne/smooth) { spread = targetSpread }
                if !spatial && max(room,cross,abs(spread-1)) < 0.00005 {
                    room = 0; cross = 0; spread = 1
                    ring.update(repeating: 0, count: 65536)
                    bassL = 0; bassR = 0; upperL = 0; upperR = 0; shadeL = 0; shadeR = 0
                } else {
                    bassL += low*(l-bassL); bassR += low*(r-bassR)
                    upperL += high*(l-upperL); upperR += high*(r-upperR)
                    ring[cursor] = upperL-bassL
                    right[cursor] = upperR-bassR
                    let side = ((l-bassL)-(r-bassR))*0.5*(spread-1)
                    ring[cursor+16384] = ring[cursor]; right[cursor+16384] = right[cursor]
                    let n = (cursor-near)&mask
                    shadeL += shadow*(ring[n]-shadeL); shadeR += shadow*(right[n]-shadeR)
                    // Mirror each early reflection across the listener. No feedback or bass send.
                    let origin = cursor + 16384
                    var reflL: Float = 0, reflR: Float = 0
                    walls[0].add(ring,right,origin-wall,1,&reflL,&reflR)
                    walls[1].add(ring,right,origin-back,0.65,&reflL,&reflR)
                    walls[2].add(ring,right,origin-ceiling,0.46,&reflL,&reflR)
                    a += side + cross*(shadeR-shadeL) + room*reflL
                    b += -side + cross*(shadeL-shadeR) + room*reflR
                    cursor = (cursor+1)&mask
                }
            }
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
        probe?.measure(input,output,count)
        peak.store(maxPeak.bitPattern, ordering: .relaxed)
        cooldown = max(0,cooldown-count)
        if cooldown == 0 && maxPeak > max(0.008,reference*1.65) {
            attack.store(true,ordering:.relaxed)
            iconAttack.store(true,ordering:.relaxed)
            cooldown = Int(sampleRate*0.145)
        }
        let response:Float = maxPeak > reference ? 0.045 : 0.22
        reference += min(1,Float(count)/(sampleRate*response))*(maxPeak-reference)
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
