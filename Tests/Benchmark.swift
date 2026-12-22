import Foundation

// Wall time for a second of stereo audio. Excludes device I/O, UI and initialization.
@main enum Benchmark {
    static func main() {
        let clock = ContinuousClock()
        for rate in [44100, 48000, 96000, 192000] {
            var input = [Float](repeating: 0, count: rate * 2)
            for i in 0..<rate {
                let t = 2 * Double.pi * Double(i) / Double(rate)
                input[2*i] = Float(0.35 * sin(440*t) + 0.1 * sin(1200*t))
                input[2*i+1] = Float(0.28 * sin(660*t) + 0.15 * sin(110*t))
            }
            var output = input
            for scene in Scene.allCases {
                let engine = Space(rate:Double(rate), mix:Mix(mode:scene.rawValue,volume:1))
                var times = [Double]()
                for pass in 0...7 {
                    let elapsed = clock.measure {
                        input.withUnsafeBufferPointer { source in
                            output.withUnsafeMutableBufferPointer { target in
                                for i in stride(from:0,to:rate,by:128) {
                                    engine.render(source.baseAddress! + i*2, target.baseAddress! + i*2, min(rate-i,128))
                                }
                            }
                        }
                    }
                    precondition(output.allSatisfy(\.isFinite) && output.contains { abs($0)>0.1 })
                    if pass > 0 {
                        let time = elapsed.components
                        times.append(Double(time.seconds)*1000 + Double(time.attoseconds)*1e-15)
                    }
                }
                print(rate,scene.name,String(format:"%.2f",times.sorted()[3]),"ms")
            }
        }
    }
}
