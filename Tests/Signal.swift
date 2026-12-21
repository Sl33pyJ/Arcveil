import Foundation

@main enum Signal {
    static func main() {
        for rate in [44100.0,48000,96000,192000] {
            let count = Int(rate)
            let input = (0..<2*count).map { Float(sin(Double($0)*0.141)*0.52) }
            let game = Space(rate:rate,mix:Mix(mode:1,volume:1))
            var out = input
            func run(_ engine: Space, _ signal:[Float], _ n:Int=128) -> [Float] {
                signal.withUnsafeBufferPointer { src in
                    out.withUnsafeMutableBufferPointer { dst in
                        for i in stride(from:0,to:count,by:n) {
                            engine.render(src.baseAddress!+2*i,dst.baseAddress!+2*i,min(n,count-i))
                        }
                    }
                }
                return out
            }
            precondition(run(game,input)==input)
            let detector = Space(rate:rate,mix:Mix(mode:0,volume:1))
            let steady = [Float](repeating:0.15,count:2*count)
            precondition(run(detector,steady) == steady)
            precondition(Float(bitPattern:detector.attack.exchange(0,ordering:.relaxed)) == 0.15)
            _ = run(detector,steady)
            precondition(detector.attack.load(ordering:.relaxed) == 0)
            let kick = [Float](repeating:0.75,count:2*count)
            precondition(run(detector,kick) == kick)
            precondition(Float(bitPattern:detector.attack.exchange(0,ordering:.relaxed)) == 0.75)
            _ = run(detector,[Float](repeating:0,count:2*count))
            precondition(detector.attack.load(ordering:.relaxed) == 0)
            let music = Space(rate:rate,mix:Mix(mode:2,volume:1))
            let start = ProcessInfo.processInfo.systemUptime
            let studio = run(music,input)
            let ms = (ProcessInfo.processInfo.systemUptime-start)*1000
            precondition(studio != input)
            precondition(run(Space(rate:rate,mix:Mix(mode:2,volume:1)),input,17)==studio)
            music.controls.store(Mix(mode:3,volume:1,depth:1,width:1.3).packed(silent:false),ordering:.relaxed)
            let cinema = run(music,input)
            precondition(cinema != studio && cinema.allSatisfy { $0.isFinite && abs($0)<=0.961 })
            precondition(run(game,input,41)==input)
            var impulse = [Float](repeating:0,count:2*count)
            impulse[count] = 0.6
            let response = run(Space(rate:rate,mix:Mix(mode:2,volume:1)),impulse)
            precondition(response[count]==0.6 && response[(count+Int(rate*0.015))...].contains { abs($0)>0.0001 })
            precondition(response.suffix(count/2).allSatisfy { abs($0)<1e-6 })
            music.controls.store(Mix(mode:0,volume:1).packed(silent:false),ordering:.relaxed)
            let direct = run(music,input)
            precondition(direct.suffix(count).elementsEqual(input.suffix(count)), "Direct must settle exactly")
            music.controls.store(Mix(mode:3).packed(silent:true),ordering:.relaxed)
            precondition(run(music,input).suffix(1000).allSatisfy { $0==0 })
            let empty = [Float](repeating:0,count:2*count)
            let clean = Space(rate:rate,mix:Mix(mode:2,volume:1))
            _ = run(clean,input)
            clean.controls.store(Mix(mode:0,volume:1).packed(silent:false),ordering:.relaxed)
            _ = run(clean,input)
            clean.controls.store(Mix(mode:2,volume:1).packed(silent:false),ordering:.relaxed)
            precondition(run(clean,empty).allSatisfy { $0 == 0 }, "A dormant room must not replay old stereo samples")
            let neutral = Space(rate:rate,mix:Mix(mode:2,volume:1,depth:0,width:1))
            precondition(run(neutral,input)==input)
            let wide = Space(rate:rate,mix:Mix(mode:2,volume:1,depth:0,width:1.3))
            let mono = input.indices.map { input[$0 & ~1] }
            precondition(run(wide,mono)==mono)
            precondition(run(wide,input) != input)
            let bad = [Float](repeating:.nan,count:count*2)
            precondition(run(wide,bad).allSatisfy { $0.isFinite })
            print("Passed at",rate,"Hz. Studio milliseconds per second",ms)
        }
    }
}
