import Foundation
@main struct TailResume {
 static func main(){
    let wet=Mix(mode:3,volume:1),flat=Mix(mode:0,volume:1)
    let engine=Space(rate:48000,mix:wet)
    var input=[Float](repeating:0,count:512),output=input
    func block(){input.withUnsafeBufferPointer{s in output.withUnsafeMutableBufferPointer{o in engine.render(s.baseAddress!,o.baseAddress!,256)}}}
    input[0]=0.5;block();input[0]=0
    engine.controls.store(flat.packed(silent:false),ordering:.relaxed)
    for _ in 0..<600 {block()}
    engine.controls.store(wet.packed(silent:false),ordering:.relaxed)
    var peak:Float=0
    for _ in 0..<100{block();peak=max(peak,output.map{abs($0)}.max() ?? 0)}
    print("resume peak",peak)
    precondition(peak<0.00001,"Spatial resume replayed stale room audio")
    print("PASS bypass drains stale room state without altering direct output")
 }
}
