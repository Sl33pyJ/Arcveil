import Foundation
@main struct RoomControls {
 static func main() throws {
    var custom=SpatialTune.fitted;custom.set(23,0.12);custom.set(26,0.18)
    var saved=Mix(mode:2,volume:0.26,tuning:custom,inputDevice:"BlackHole16ch_UID",outputDevice:"headphones")
    saved.selectScene(3)
    precondition(saved.spatialTune==SpatialTune.room,"Room must not inherit Studio's custom knobs")
    var room=saved.spatialTune;room.set(26,1.2);saved.tuning=room
    saved.selectScene(2);precondition(saved.spatialTune==custom)
    saved.selectScene(0);saved.selectScene(3);precondition(saved.spatialTune==room)
    precondition(saved.volume==0.26 && saved.inputDevice=="BlackHole16ch_UID" && saved.outputDevice=="headphones")
    let decoded=try JSONDecoder().decode(Mix.self,from:JSONEncoder().encode(saved));precondition(decoded==saved)
    print("PASS distinct Studio/Room tunings, Direct return, routing/volume retention and persistence")
    var changed=SpatialTune.fitted
    changed.set(8,4);changed.set(23,1.4);changed.set(26,1.1)
    let edited=changed
    changed.reset([23],to:.fitted)
    precondition(changed.values[23]==SpatialTune.fitted.values[23] && changed.values[26]==edited.values[26] && changed.values[8]==4)
    changed.reset(SpatialKnob.controls[3].map(\.index),to:.room)
    precondition(changed.values[23]==SpatialTune.room.values[23] && changed.values[26]==SpatialTune.room.values[26] && changed.values[8]==4)
    print("PASS individual reset and open-group reset preserve all other surround settings")
    for rate in [44100.0,48000,96000] {
        var dry=Mix(mode:2,volume:0.26);var tune=dry.spatialTune;tune.set(23,0);dry.tuning=tune
        let engine=Space(rate:rate,mix:dry)
        precondition(engine.head.ready)
        let count=Int(rate*2)
        var signal=[Float](repeating:0,count:count*2);signal[0]=0.5;signal[1]=0.35
        func run(_ values:[Float])->[Float] {
            var output=[Float](repeating:0,count:values.count)
            values.withUnsafeBufferPointer{input in output.withUnsafeMutableBufferPointer{out in
                for i in stride(from:0,to:count,by:128){engine.render(input.baseAddress!+2*i,out.baseAddress!+2*i,min(128,count-i))}
            }}
            return output
        }
        func late(_ values:[Float])->Double {values.dropFirst(Int(rate*0.25)*2).reduce(0){$0+Double($1*$1)}}
        let silence=[Float](repeating:0,count:count*2)
        let dryOut=run(signal)
        var short=dry;short.tuning!.set(23,2);short.tuning!.set(26,0.15)
        engine.updateSpatial(short);Thread.sleep(forTimeInterval:0.7);_ = run(silence)
        let shortOut=run(signal)
        var long=short;long.tuning!.set(26,1.2)
        engine.updateSpatial(long);Thread.sleep(forTimeInterval:0.7);_ = run(silence)
        let longOut=run(signal)
        let a=late(dryOut),b=late(shortOut),c=late(longOut)
        precondition(a<1e-14 && b>0 && c>b*20,"Room amount and decay must update the running stereo renderer")
        precondition(longOut.allSatisfy{$0.isFinite && abs($0)<=0.96001})
        print("PASS running stereo Room/Decay updates",rate,"late energy",a,b,c)
    }
 }
}
