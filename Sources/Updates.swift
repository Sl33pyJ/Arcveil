import SwiftUI
import CryptoKit
import Darwin

struct PublicRelease: Decodable, Sendable {
    struct Asset: Decodable, Sendable {
        let name: String
        let browser_download_url: URL
        let digest: String?
    }
    let tag_name: String
    let prerelease: Bool
    let draft: Bool
    let assets: [Asset]
    var version:String { String(tag_name.dropFirst()) }

    func package(after current:String) throws -> Asset? {
        guard !draft, !prerelease, tag_name.range(of:#"^v[0-9]+\.[0-9]+\.[0-9]+$"#,options:.regularExpression) != nil else {
            throw URLError(.badServerResponse)
        }
        guard version.compare(current,options:.numeric) == .orderedDescending else { return nil }
        let name = "Arcveil-\(version)-arm64.zip"
        let path = "https://github.com/Sl33pyJ/Arcveil/releases/download/\(tag_name)/\(name)"
        guard let asset = assets.first(where: { $0.name == name && $0.browser_download_url.absoluteString == path }),
              asset.digest?.range(of:"^sha256:[0-9a-f]{64}$",options:.regularExpression) != nil else { throw URLError(.fileDoesNotExist) }
        return asset
    }

    static func fetch() async throws -> Self {
        let url = URL(string:"https://api.github.com/repos/Sl33pyJ/Arcveil/releases/latest")!
        var request = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:20)
        request.setValue("Arcveil",forHTTPHeaderField:"User-Agent")
        let (data,response) = try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Self.self,from:data)
    }

    func install(_ asset:Asset, at target:URL) async throws {
        let (data,response) = try await URLSession.shared.data(from:asset.browser_download_url)
        try stage(data, status:(response as? HTTPURLResponse)?.statusCode, asset:asset, at:target)
    }

    func stage(_ data:Data, status:Int?, asset:Asset, at target:URL) throws {
        let hash = SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
        guard status == 200, asset.digest == "sha256:"+hash,
              target.pathExtension == "app" else { throw URLError(.cannotDecodeContentData) }
        let fm = FileManager.default
        let dir = target.deletingLastPathComponent().appendingPathComponent(".arcveil-"+UUID().uuidString)
        try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:dir) }
        let zip = dir.appendingPathComponent(asset.name)
        try data.write(to:zip)
        func run(_ path:String,_ args:[String]) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath:path)
            process.arguments = args
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw URLError(.cannotOpenFile) }
        }
        try run("/usr/bin/ditto",["-x","-k",zip.path,dir.path])
        let staged = dir.appendingPathComponent("Arcveil.app")
        try run("/usr/bin/codesign",["--verify","--strict","--deep",staged.path])
        guard let bundle = Bundle(url:staged), bundle.bundleIdentifier == "com.sl33pybuilds.Arcveil",
              bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String == version,
              renamex_np(staged.path,target.path,UInt32(RENAME_SWAP)) == 0 else {
            throw URLError(.cannotWriteToFile)
        }
    }
}

@MainActor final class ReleaseCheck: ObservableObject {
    static let shared = ReleaseCheck()
    @Published var text = "Stable releases from GitHub"
    @Published var busy = false
    @Published var available:PublicRelease?
    @Published var installed = false
    private var timer:Timer?
    var current:String { Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "0.10.0" }
    func start() {
        due()
        timer = Timer.scheduledTimer(withTimeInterval:3600,repeats:true) { _ in
            Task { @MainActor in ReleaseCheck.shared.due() }
        }
    }
    func due() {
        let prefs = UserDefaults.standard
        let days = prefs.object(forKey:"updateDays") as? Int ?? 7
        if days > 0 && available == nil && Date().timeIntervalSince1970-prefs.double(forKey:"lastUpdateCheck") >= Double(days)*86400 { check() }
    }
    func check(install:Bool = false) {
        guard !busy && !installed else { return }
        busy = true
        text = install ? "Downloading and verifying…":"Checking GitHub…"
        Task {
            defer { busy = false }
            do {
                let release = try await PublicRelease.fetch()
                let package = try release.package(after:current)
                UserDefaults.standard.set(Date().timeIntervalSince1970,forKey:"lastUpdateCheck")
                if let package {
                    if install && release.tag_name == available?.tag_name {
                        try await release.install(package,at:Bundle.main.bundleURL)
                        installed = true
                        available = nil
                        text = "Installed \(release.tag_name). Quit and reopen Arcveil."
                    } else {
                        available = release
                        text = "\(release.tag_name) available"
                    }
                } else {
                    available = nil
                    text = "Up to date · \(current)"
                }
            } catch {
                text = "Update failed. "+error.localizedDescription
            }
        }
    }
}

struct UpdateControls:View {
    @ObservedObject var check = ReleaseCheck.shared
    @AppStorage("updateDays") var days = 7
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Label("Updates",systemImage:"arrow.triangle.2.circlepath").font(.headline)
                Info("Updates","Checks GitHub while Arcveil runs. You choose when to install. Quit and reopen to use the new version.")
                Spacer()
                Picker("Check frequency",selection:$days) {
                    Text("Manually").tag(0)
                    Text("Daily").tag(1)
                    Text("Weekly").tag(7)
                    Text("Every two weeks").tag(14)
                    Text("Monthly").tag(30)
                }.labelsHidden().fixedSize()
            }
            HStack {
                Text(check.text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer()
                if !check.installed {
                    Button(check.available == nil ? "Check now":"Install update") {
                        check.check(install:check.available != nil)
                    }.disabled(check.busy)
                }
            }
        }
    }
}
