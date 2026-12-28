import AssetInventory
import Foundation

/// How much Apple Intelligence's models take. macOS keeps them where no app may look, but it keeps a
/// list of them too, with their sizes, and on some versions it tells anyone who asks.
public enum AppleIntelligence {
    static let id = "apple-intelligence"
    static let name = "Apple Intelligence"

    /// The argument that makes aidu print the size and quit. It runs itself with it, so that if macOS's
    /// side crashes or hangs, only that run goes with it.
    public static let sizeArgument = "--apple-intelligence-size"

    /// The kinds of download Apple Intelligence uses, by how macOS names them. Siri's voices, speech
    /// recognition and translation are in the same list, and aren't its.
    private static let kinds = [
        "com.apple.MobileAsset.UAF.FM.", "com.apple.MobileAsset.UAF.IF.",
        "com.apple.MobileAsset.UAF.Photos.MagicCleanup", "com.apple.MobileAsset.UAF.Photos.SpatialPhotosRelive",
    ]

    /// Prints the size and ends this process.
    public static func printSizeAndExit() -> Never {
        guard let json = AiduAssetInventory(), let bytes = bytes(inInventory: json) else { exit(1) }
        print(bytes)
        exit(0)
    }

    /// What the models in macOS's list take. Nil when the list isn't one that can be read, or has none
    /// of them: "0 GB" would be a guess, since the models may well be there.
    static func bytes(inInventory json: Data) -> Int64? {
        guard let list = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let assets = list["SystemAssets"] as? [[String: Any]]
        else { return nil }
        var total: Int64 = 0
        for asset in assets {
            guard (asset["isPresentOnDevice"] as? NSNumber)?.boolValue == true,
                  let metadata = asset["metadata"] as? [String: Any],
                  let kind = metadata["AssetType"] as? String, kinds.contains(where: kind.hasPrefix)
            else { continue }
            let size = metadata["com.apple.UnifiedAssetFramework.UnarchivedSize"] ?? metadata["_UnarchivedSize"]
            total += (size as? NSNumber)?.int64Value ?? (size as? String).flatMap { Int64($0) } ?? 0
        }
        return total > 0 ? total : nil
    }

    /// Asks macOS in a process of its own: `program` is aidu itself.
    static func size(askedBy program: URL, timeout: TimeInterval = 20) -> Int64? {
        let process = Process()
        let output = Pipe()
        process.executableURL = program
        process.arguments = [sizeArgument]
        process.standardOutput = output
        // Not /dev/null, which would have to be opened for writing.
        process.standardError = Pipe()
        guard (try? process.run()) != nil else { return nil }
        let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
        let printed = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        deadline.cancel()
        return process.terminationStatus == 0 ? Int64(printed.trimmingCharacters(in: .whitespacesAndNewlines)) : nil
    }

    /// Whether its models are on this Mac. The names of their folders can be listed, though not what is
    /// inside them.
    static func isIn(_ assets: String = "/System/Library/AssetsV2") -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: assets)) ?? [])
            .contains { $0.hasPrefix("com_apple_MobileAsset_UAF_FM_") }
    }

    /// The report with Apple Intelligence in it, by the size macOS gave.
    static func added(to report: Report, bytes: Int64?, isOnThisMac: Bool = isIn()) -> Report {
        var apps = report.apps, gaps = report.notCounted
        if let bytes {
            apps.append(Report.App(id: id, name: name, parts: [
                Report.Part(kind: .system, title: "Apple's models",
                            note: "macOS downloads them by itself, and keeps them where no app may remove them. What you can do: "
                                + "https://mopup.online/guides/apple-intelligence-storage-mac",
                            bytes: bytes, paths: []),
            ]))
        } else if isOnThisMac {
            gaps.append(Report.Gap(id: id, name: name, reason: .sizeUnknown, path: nil))
        }
        return Report(apps: apps, notCounted: gaps, diskBytes: report.diskBytes, freeBytes: report.freeBytes)
    }
}
