import Darwin
import Foundation

/// Where to look on this Mac.
struct Places: Sendable {
    let home: String
    let applications: [String]
    /// Where Homebrew may be: one folder on Apple silicon, another on Intel.
    let homebrew: [String]
    let temporary: String
    /// Folders the user moved with a setting, by the folder that each replaces.
    let moved: [String: String]
    /// Whether macOS shows this program what other apps keep in their containers.
    let seesContainers: Bool

    init(home: String, applications: [String], homebrew: [String], temporary: String,
         environment: [String: String] = [:], seesContainers: Bool) {
        self.home = home
        self.applications = applications
        self.homebrew = homebrew
        self.temporary = temporary
        self.seesContainers = seesContainers
        var moved: [String: String] = [:]
        for (setting, folder) in Self.settings {
            guard let value = environment[setting] else { continue }
            let path = value.hasPrefix("~/") ? home + value.dropFirst() : value
            guard path.hasPrefix("/"), path.count > 1 else { continue }
            moved[folder] = path.hasSuffix("/") ? String(path.dropLast()) : path
        }
        self.moved = moved
    }

    static func current() -> Places {
        let home = NSHomeDirectory()
        return Places(home: home, applications: ["/Applications", home + "/Applications"],
                      homebrew: ["/opt/homebrew", "/usr/local"], temporary: "/private/tmp",
                      environment: ProcessInfo.processInfo.environment, seesContainers: hasFullDiskAccess(home: home))
    }

    /// Settings that move a folder, with the folder each one moves.
    private static let settings = [
        ("CLAUDE_CONFIG_DIR", ".claude"), ("CODEX_HOME", ".codex"),
        ("OLLAMA_MODELS", ".ollama/models"), ("LLAMA_CACHE", "Library/Caches/llama.cpp"),
        ("HF_HOME", ".cache/huggingface"), ("HF_HUB_CACHE", ".cache/huggingface/hub"),
        ("TORCH_HOME", ".cache/torch"),
    ]

    /// Everywhere a listed folder can be: in the home folder, and where a setting moved it.
    /// A `*` at the end of its name stands for any ending.
    func paths(for folder: String) -> [String] {
        if folder.hasPrefix(Self.temporaryPrefix) { return [temporary + "/" + folder.dropFirst(Self.temporaryPrefix.count)] }
        var paths = [home + "/" + folder]
        for (original, new) in moved.sorted(by: { $0.key < $1.key }) {
            if folder == original { paths.append(new) }
            if folder.hasPrefix(original + "/") { paths.append(new + folder.dropFirst(original.count)) }
        }
        return paths.flatMap(Self.expand)
    }

    /// How the list of apps writes a folder among macOS's temporary files.
    static let temporaryPrefix = "tmp:"

    private static func expand(_ path: String) -> [String] {
        guard path.hasSuffix("*") else { return [path] }
        let folder = (path as NSString).deletingLastPathComponent
        let start = (path as NSString).lastPathComponent.dropLast()
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
            .filter { $0.hasPrefix(start) }.sorted().map { folder + "/" + $0 }
    }

    // MARK: Full Disk Access

    /// Without it, up to macOS 26 opening another app's container puts a question on the screen, one
    /// for each app. So this finds out from places that macOS opens or refuses without a word.
    private static func hasFullDiskAccess(home: String) -> Bool {
        guard opens(home + "/.Trash") else { return false }
        // Since macOS 27.3 people can give a program a few folders instead, and the Trash may be one.
        // These are macOS's own, so nobody would pick them.
        let comesInParts = ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
        return !comesInParts || [
            "/Library/Preferences/com.apple.TimeMachine.plist", "/private/var/db/com.apple.backgroundtaskmanagement",
            "/private/var/db/os_eligibility", "/Library/Trial",
        ].contains(where: opens)
    }

    private static func opens(_ path: String) -> Bool {
        let file = open(path, O_RDONLY | O_CLOEXEC)
        guard file >= 0 else { return false }
        close(file)
        return true
    }
}
