import Foundation
import CryptoKit

@main
struct ReleaseTest {
    static func main() throws {
        let version = CommandLine.arguments[1]
        let name = "Arcveil-\(version)-arm64.zip"
        let data = try Data(contentsOf:URL(fileURLWithPath:"build/"+name))
        let hash = SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
        let url = URL(string:"https://github.com/Sl33pyJ/Arcveil/releases/download/v\(version)/\(name)")!
        let asset = PublicRelease.Asset(name:name,browser_download_url:url,digest:"sha256:"+hash)
        let release = PublicRelease(tag_name:"v"+version,prerelease:false,draft:false,assets:[asset])
        let old = try release.package(after:"0.1.0")
        let current = try release.package(after:version)
        let newer = try release.package(after:"100.0.0")
        precondition(old != nil && current == nil && newer == nil)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let target = dir.appendingPathComponent("Arcveil.app")
        try FileManager.default.createDirectory(at:target,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        do {
            try release.stage(Data(),status:200,asset:asset,at:target)
            fatalError("Bad digest accepted")
        } catch { }
        try release.stage(data,status:200,asset:asset,at:target)
        precondition(FileManager.default.isExecutableFile(atPath:target.appendingPathComponent("Contents/MacOS/Arcveil").path))
        print("PASS release selection, digest rejection, bundle verification and swap")
    }
}
