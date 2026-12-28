import Foundation
import AppKit
@main struct SurroundPreviewLive {
 @MainActor static func main() throws {
    NSApplication.shared.setActivationPolicy(.accessory);NSApplication.shared.finishLaunching()
    let test=SurroundTest.shared
    test.start(.fitted,level:0.03)
    defer{test.stop()}
    RunLoop.current.run(until:Date().addingTimeInterval(1.0))
    guard test.playing,test.error.isEmpty else{throw RouteError(message:"Surround test could not start: "+test.error)}
    test.compare(true);RunLoop.current.run(until:Date().addingTimeInterval(0.3))
    test.compare(false);RunLoop.current.run(until:Date().addingTimeInterval(0.3))
    test.stop();precondition(!test.playing && !test.busy)
    print("PASS quiet generated surround preview on physical output, Plain/Surround commands and stop")
 }
}
