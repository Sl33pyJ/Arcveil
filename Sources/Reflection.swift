import Accelerate
import Foundation

// Reversed near and far ear kernels, prepared once at the output rate.
final class Reflection {
    private let near, far: UnsafeMutablePointer<Float>
    private let length: Int

    init(_ samples: [Int16], _ rate: Double) {
        length = Int(ceil(128*rate/44100))
        near = .allocate(capacity:length)
        far = .allocate(capacity:length)
        let step = 44100/rate, cutoff = min(1,1/step)
        for i in 0..<length {
            let t = Double(i)*step
            var a = 0.0, b = 0.0
            for j in max(0,Int(t)-16)...min(127,Int(t)+16) {
                let x = t-Double(j)
                if abs(x)>=16 { continue }
                let p = Double.pi*x*cutoff
                let sinc = abs(p)<1e-8 ? 1 : sin(p)/p
                let w = sinc*cutoff*step*(0.5+0.5*cos(Double.pi*x/16))/32768
                a += w*Double(samples[j*2+1])
                b += w*Double(samples[j*2])
            }
            near[length-i-1] = Float(a)
            far[length-i-1] = Float(b)
        }
    }
    deinit { near.deallocate(); far.deallocate() }
    func add(_ l: UnsafePointer<Float>, _ r: UnsafePointer<Float>, _ end: Int,
             _ gain: Float, _ left: inout Float, _ right: inout Float) {
        let start = end-length+1
        var a: Float = 0, b: Float = 0
        vDSP_dotpr(l+start,1,near,1,&a,vDSP_Length(length))
        vDSP_dotpr(r+start,1,far,1,&b,vDSP_Length(length))
        left += (a+b)*gain
        vDSP_dotpr(r+start,1,near,1,&a,vDSP_Length(length))
        vDSP_dotpr(l+start,1,far,1,&b,vDSP_Length(length))
        right += (a+b)*gain
    }
}
