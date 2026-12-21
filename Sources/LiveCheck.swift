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
    if !passed { throw RouteError(message:"Check failed. Verify both streams are playing and permissions are enabled.") }
}
