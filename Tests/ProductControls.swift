import Foundation
import AppKit
@main struct ProductControls {
 @MainActor static func main() throws {
    precondition(ThemeEntry.all.count==194)
    let light=ThemeEntry.all.filter{$0.ink.isLight},dark=ThemeEntry.all.filter{!$0.ink.isLight}
    precondition(light.count==63 && dark.count==131)
    precondition(Set(ThemeEntry.all.map{$0.name.lowercased()}).count==ThemeEntry.all.count)
    let original=Mix(mode:3,volume:0.42,mute:true,tuning:.room,inputDevice:"input-private-id",outputDevice:"output-private-id",sideFirst:true)
    let bypass=original.processing(bypass:true)
    precondition(bypass.mode==0 && bypass.volume==original.volume && bypass.mute && bypass.inputDevice==original.inputDevice && bypass.outputDevice==original.outputDevice && bypass.tuning==original.tuning)
    precondition(original.mode==3 && original.processing(bypass:false)==original)
    let fixture=try TuningLibrary.decode(Data(contentsOf:URL(fileURLWithPath:"Tests/Fixtures/tuning-library.json")))
    precondition(fixture.presets.first?.name=="Portable room")
    let p=SoundTuning(name:"Quiet room",mode:3,values:SpatialTune.room.values)
    let data=try JSONEncoder().encode(TuningLibrary(presets:[p]))
    let decoded=try TuningLibrary.decode(data)
    precondition(decoded.presets==[p])
    func rejects(_ data:Data){do{_ = try TuningLibrary.decode(data);fatalError("Accepted invalid library")}catch{}}
    rejects(Data(repeating:32,count:131073))
    rejects(try JSONEncoder().encode(TuningLibrary(schema:2,presets:[p])))
    rejects(try JSONEncoder().encode(TuningLibrary(presets:[p,p])))
    var bad=p;bad.values[23]=100;rejects(try JSONEncoder().encode(TuningLibrary(presets:[bad])))
    bad=p;bad.name="bad\nname";rejects(try JSONEncoder().encode(TuningLibrary(presets:[bad])))
    rejects(Data("{\"schema\":1,\"presets\":[],\"volume\":1}".utf8))
    let m=Mixer();m.testing=true;m.preview=true;m.selected=["fixture"];m.mixes=["fixture":original];m.solo="fixture";m.paused=true;m.spatialBypass=true
    m.reconnect()
    precondition(m.selected==["fixture"] && m.mixes["fixture"]==original && m.solo=="fixture" && m.paused && m.spatialBypass)
    let report=m.audioReport();precondition(!report.contains("input-private-id") && !report.contains("output-private-id") && !report.contains("DesignLab"))
    print("PASS bypass state, bounded portable tuning format, invalid imports, reconnect preservation and diagnostic privacy")
 }
}
