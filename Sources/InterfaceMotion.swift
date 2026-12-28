import SwiftUI

// Shared task-UI timings. Decorative activity has a separate, bounded clock.
enum InterfaceMotion {
    static let state:Animation = .timingCurve(0.22,0.75,0.26,1,duration:0.265)
    static let navigation:Animation = .timingCurve(0.2,0.55,0.26,1,duration:0.245)
    static let drawer:Animation = .easeOut(duration:0.22)
    static let tab:Animation = .easeOut(duration:0.15)
    static let number:Animation = .easeOut(duration:0.08)
}
