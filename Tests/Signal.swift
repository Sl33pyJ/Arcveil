import Foundation
@main enum Signal {
 static func main(){
    let old=Data(#"{"mode":2,"volume":0.4,"depth":0.5,"width":1,"mute":false}"#.utf8)
    precondition((try! JSONDecoder().decode(Mix.self,from:old)).tuning==nil)
    for rate in [44100.0,48000,96000,192000]{
        let n=Int(rate)
        let input=(0..<2*n).map{Float(sin(Double($0)*0.141)*0.52)}
        func run(_ engine:Space,_ signal:[Float],_ block:Int=128)->[Float]{
            var output=signal
            signal.withUnsafeBufferPointer{source in output.withUnsafeMutableBufferPointer{target in
                for i in stride(from:0,to:n,by:block){
                    engine.render(source.baseAddress!+2*i,target.baseAddress!+2*i,min(block,n-i))
                }
            }}
            return output
        }
        let direct=Space(rate:rate,mix:Mix(mode:0,volume:1))
        let native=Space(rate:rate,mix:Mix(mode:1,volume:1))
        precondition(run(direct,input)==input && run(native,input,41)==input)
        let studio=Space(rate:rate,mix:Mix(mode:2,volume:1))
        precondition(studio.head.ready)
        let reference=run(studio,input)
        precondition(reference != input && reference.allSatisfy{$0.isFinite && abs($0)<=0.96001})
        precondition(run(Space(rate:rate,mix:Mix(mode:2,volume:1)),input,17)==reference)
        let room=Mix(mode:3,volume:1)
        precondition(studio.head.prepare(room.spatialTune))
        studio.controls.store(room.packed(silent:false),ordering:.relaxed)
        precondition(run(studio,input) != reference)
        studio.controls.store(Mix(mode:0,volume:1).packed(silent:false),ordering:.relaxed)
        precondition(run(studio,input).suffix(n).elementsEqual(input.suffix(n)))
        studio.controls.store(Mix(mode:3).packed(silent:true),ordering:.relaxed)
        precondition(run(studio,input).suffix(n).allSatisfy{$0==0})
        var impulse=[Float](repeating:0,count:2*n);impulse[Int(rate*0.1)*2]=0.6
        let response=run(Space(rate:rate,mix:Mix(mode:2,volume:1)),impulse)
        precondition(response != impulse && response.contains{abs($0)>0.0001})
        precondition(response.suffix(n/3).allSatisfy{abs($0)<0.0001})
        let poison=[Float](repeating:.nan,count:2*n)
        precondition(run(studio,poison).allSatisfy(\.isFinite))
        let other=Space(rate:rate,mix:Mix(mode:2,volume:1))
        let otherBefore=run(other,input)
        direct.controls.store(Mix(mode:0,volume:0.1).packed(silent:false),ordering:.relaxed)
        _=run(direct,input)
        let independent=Space(rate:rate,mix:Mix(mode:2,volume:1))
        precondition(run(independent,input)==otherBefore)
        print("PASS Direct and Native transparency, fitted room, sample blocks, mute, isolation and finite output at",rate)
    }
 }
}
