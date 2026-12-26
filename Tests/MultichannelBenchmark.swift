import Foundation
@main struct MultichannelBenchmark {
 static func main(){
    let rate=48000,clock=ContinuousClock()
    var input=[Float](repeating:0,count:rate*8),output=[Float](repeating:0,count:rate*2),seed:UInt32=2871
    for i in input.indices{seed=1664525 &* seed &+ 1013904223;input[i]=(Float(seed>>8)/Float(0xFFFFFF)-0.5)*0.04}
    for mode in [2,3]{
        let engine=Space(rate:48000,mix:Mix(mode:mode,volume:1));var times=[Double]()
        for pass in 0..<6 {
            let elapsed=clock.measure{
                input.withUnsafeBufferPointer{source in output.withUnsafeMutableBufferPointer{dest in
                    for i in stride(from:0,to:rate,by:128){engine.render(source.baseAddress!+i*8,dest.baseAddress!+i*2,min(128,rate-i),channels:8)}
                }}
            }
            precondition(output.allSatisfy(\.isFinite) && output.contains{abs($0)>0.001})
            if pass>0{let t=elapsed.components;times.append(Double(t.seconds)*1000+Double(t.attoseconds)*1e-15)}
        }
        print(mode==2 ? "Studio":"Room",String(format:"%.2f",times.sorted()[2]),"ms per second of eight-channel 48 kHz input")
    }
 }
}
