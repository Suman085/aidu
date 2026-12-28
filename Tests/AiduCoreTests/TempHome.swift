import CryptoKit
import Foundation
@testable import AiduCore

/// A throwaway home folder, so tests never go near the real one.
struct TempHome {
    let path: String
    static let mb = 1_000_000
    static let support = "Library/Application Support"
    /// Every Mac has this one, and it isn't the disk with the home folders.
    static let otherDisk = "/System/Volumes/Preboot"

    init() throws {
        path = FileManager.default.temporaryDirectory.appendingPathComponent("aidu-tests-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    func full(_ relative: String) -> String { path + "/" + relative }

    @discardableResult
    func write(_ relative: String, megabytes: Int = 0, text: String = "some text") throws -> String {
        try folder((relative as NSString).deletingLastPathComponent)
        let data = megabytes > 0 ? Data(repeating: 7, count: megabytes * Self.mb) : Data(text.utf8)
        try data.write(to: URL(fileURLWithPath: full(relative)))
        return full(relative)
    }

    func folder(_ relative: String) throws {
        try FileManager.default.createDirectory(atPath: full(relative), withIntermediateDirectories: true)
    }

    func link(_ relative: String, to target: String) throws {
        try folder((relative as NSString).deletingLastPathComponent)
        try FileManager.default.createSymbolicLink(atPath: full(relative), withDestinationPath: target)
    }

    func app(_ name: String, _ bundleID: String, megabytes: Int = 6) throws {
        try write("Applications/\(name).app/Contents/Info.plist",
                  text: "<plist><dict><key>CFBundleIdentifier</key><string>\(bundleID)</string></dict></plist>")
        try write("Applications/\(name).app/Contents/MacOS/\(name)", megabytes: megabytes)
    }

    /// Counts this home folder. A setting may only lead into it, or a test would walk through the
    /// files of whoever runs it. The one other place allowed is on another disk, which isn't counted.
    func measure(environment: [String: String] = [:], seesContainers: Bool = true) -> Report {
        for value in environment.values {
            precondition(value.isEmpty || value == "/" || value.hasPrefix("~/") || value.hasPrefix(path) || value == Self.otherDisk)
        }
        return Footprint.measure(Places(home: path, applications: [full("Applications")], homebrew: [full("brew")],
                                 temporary: full("tmp"), environment: environment, seesContainers: seesContainers))
    }

    func remove() { try? FileManager.default.removeItem(atPath: path) }
}

/// An Ollama models folder, written the way Ollama writes one. Files are told apart by a label, and
/// the same label is the same file.
struct OllamaFixture {
    let home: TempHome
    var folder = ".ollama/models"

    static func digest(_ data: Data) -> String {
        "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func blob(_ digest: String) -> String { "\(folder)/blobs/\(digest.replacingOccurrences(of: ":", with: "-"))" }

    /// Sizes in megabytes, 0 for a small text such as a license.
    func manifest(_ files: [String: Int]) throws -> Data {
        let layers = try files.map { label, megabytes in
            let digest = Self.digest(Data(label.utf8))
            if !FileManager.default.fileExists(atPath: home.full(blob(digest))) { try home.write(blob(digest), megabytes: megabytes) }
            return ["digest": digest]
        }
        return try JSONSerialization.data(withJSONObject: ["schemaVersion": 2, "config": ["digest": ""], "layers": layers] as [String: Any])
    }

    /// A model in the older folder, with a manifest of its own: `<host>/<namespace>/<model>/<tag>`.
    func add(_ name: String, _ files: [String: Int]) throws {
        try home.write("\(folder)/manifests/\(name)", text: String(decoding: manifest(files), as: UTF8.self))
    }

    /// A model in the newer folder: its manifest is a file in `blobs`, and its name a link to it.
    @discardableResult
    func link(_ name: String, to manifest: Data) throws -> String {
        let digest = Self.digest(manifest)
        try home.write(blob(digest), text: String(decoding: manifest, as: UTF8.self))
        try home.link("\(folder)/manifests-v2/\(name)", to: "../../../../blobs/" + digest.replacingOccurrences(of: ":", with: "-"))
        return digest
    }

    var models: [DownloadedModel] { Models.ollama(in: home.full(folder)) }
}

/// Sizes on disk are rounded up to whole blocks, and small files ride along.
func isAbout(_ bytes: Int64?, _ megabytes: Int) -> Bool {
    bytes.map { abs($0 - Int64(megabytes * TempHome.mb)) < 200_000 } ?? false
}
