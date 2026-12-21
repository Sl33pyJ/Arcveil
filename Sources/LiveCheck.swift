import Foundation
import CoreAudio
import AppKit
import Synchronization
@MainActor func liveCheck() throws {
    let m = Mixer()
    m.testing = true
    m.refresh()
    guard let s = m.apps.first(where: { $0.name.contains("Safari") }),
          let i = m.apps.first(where: { $0.name.contains("IINA") }), s.id != i.id else {
        throw RouteError(message:"Need Safari and IINA. Found " + m.apps.map(\.name).joined(separator:", "))
    }
    m.mixes = [s.id:Mix(mode:0,volume:1),i.id:Mix(mode:0,volume:1)]
    m.selected = [s.id,i.id]
    defer { m.shutdown() }
    m.refresh()
    guard let a = m.engine(s.id), let b = m.engine(i.id), a !== b else { throw RouteError(message:m.warning) }
    print(m.output,s.name,s.processes,i.name,i.processes)
    var passed = true
    let stages = [(0,0),(0,3),(2,3),(2,0),(0,0),(2,0),(0,0)]
    for (x,y) in stages {
        if m.mix(s.id).mode != x { m.update(s.id) { $0.mode = x; $0.depth = 0.8 } }
        if m.mix(i.id).mode != y { m.update(i.id) { $0.mode = y; $0.depth = 0.8 } }
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))
        let first = [a,b].map { $0.probe!.totals() }
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        for (index,dsp) in [a,b].enumerated() {
            let t = dsp.probe!.totals(), f = first[index]
            let input = t.0-f.0, residual = t.1-f.1
            let mode = index==0 ? x:y
            let ratio = sqrt(Double(residual)/max(1,Double(input)))
            if input < 1000 || t.2-f.2 < 4000 || dsp.incompatible.load(ordering:.relaxed)
                || (mode == 0 ? ratio != 0 : ratio < 0.0001) { passed = false }
            print(index==0 ? "Safari":"IINA",mode,"samples",t.2-f.2,"input energy",input,"relative difference",ratio,"incompatible",dsp.incompatible.load(ordering:.relaxed))
        }
    }
    func checkGain(_ action:String, _ expected:[Double]) {
        RunLoop.current.run(until:Date().addingTimeInterval(0.25))
        let first = [a,b].map { $0.probe!.totals() }
        RunLoop.current.run(until:Date().addingTimeInterval(0.5))
        let gains = [a,b].enumerated().map { index,dsp -> Double in
            let t = dsp.probe!.totals(), f = first[index]
            guard t.0-f.0 > 1000, t.2-f.2 > 2000 else { return -1 }
            return 1-sqrt(Double(t.1-f.1)/Double(t.0-f.0))
        }
        print(action,gains)
        if !zip(gains,expected).allSatisfy({ abs($0-$1)<0.001 }) { passed = false }
    }
    m.update(s.id) { $0.volume = 0.4 }
    checkGain("Safari gain",[0.4,1])
    m.update(i.id) { $0.mute = true }
    checkGain("Mute IINA",[0.4,0])
    m.update(i.id) { $0.mute = false; $0.mode = Scene.arena.rawValue }
    m.toggleSolo(i.id)
    checkGain("Solo Arena",[0,1])
    m.toggleSolo(nil)
    checkGain("Clear solo",[0.4,1])
    m.toggle(s.id)
    guard m.engine(s.id) == nil, m.engine(i.id) === b else { throw RouteError(message:"Disconnect failed") }
    m.toggle(s.id)
    m.togglePause()
    guard m.engine(s.id) == nil, m.engine(i.id) == nil else { throw RouteError(message:"Pause failed") }
    m.togglePause()
    RunLoop.current.run(until:Date().addingTimeInterval(0.8))
    for app in [s,i] {
        guard let probe = m.engine(app.id)?.probe, probe.totals().0 > 0 else {
            throw RouteError(message:"Resume failed for " + app.name)
        }
    }
    print("Both routes resumed with signal")
    if !passed { throw RouteError(message:"Check failed. Verify both streams are playing and permissions are enabled.") }
}
