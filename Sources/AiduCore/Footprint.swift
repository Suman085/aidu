import Darwin
import Foundation
import Synchronization

/// Adds up what AI takes. Every file counts once, for the most specific line that covers it, so the
/// lines of an app add up to the app, and the apps add up to the total.
public enum Footprint {
    /// Lines smaller than this join "Everything else", and an app that comes to less isn't shown.
    static let minimum: Int64 = 5_000_000
    /// The same for a downloaded model: a program can download a hundred small ones.
    static let modelMinimum: Int64 = 50_000_000

    /// What the known apps take, and Apple Intelligence beside them. macOS takes its time to answer
    /// about that, so both are looked up at once. `program` is aidu itself, which does the asking.
    public static func measureEverything(askedBy program: URL?) -> Report {
        let found = Found()
        DispatchQueue.concurrentPerform(iterations: 2) { job in
            if job == 0 {
                let report = measure(.current())
                found.report.withLock { $0 = report }
            } else if let program {
                let bytes = AppleIntelligence.size(askedBy: program)
                found.appleIntelligence.withLock { $0 = bytes }
            }
        }
        return AppleIntelligence.added(to: found.report.withLock { $0 }, bytes: found.appleIntelligence.withLock { $0 })
    }

    private final class Found: Sendable {
        let report = Mutex(Report(apps: []))
        let appleIntelligence = Mutex<Int64?>(nil)
    }

    /// Looks through the folders of every known app.
    static func measure(_ places: Places) -> Report {
        let layout = Layout(places, KnownApp.all)
        let roots = layout.roots
        let total = Mutex([Int64](repeating: 0, count: layout.lines.count))
        DispatchQueue.concurrentPerform(iterations: roots.count) { index in
            let counted = count(roots[index], in: layout)
            total.withLock { total in
                for (line, bytes) in counted { total[line] += bytes }
            }
        }
        let disk = try? URL(fileURLWithPath: places.home)
            .resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return Report(apps: layout.apps(total.withLock { $0 }), notCounted: layout.gaps,
                      diskBytes: disk?.volumeTotalCapacity.map(Int64.init), freeBytes: disk?.volumeAvailableCapacityForImportantUsage)
    }

    /// What each line gets from the files in `root`.
    private static func count(_ root: String, in layout: Layout) -> [Int: Int64] {
        guard let start = layout.owners[root] else { return [:] }
        guard FileInfo.kind(root) == S_IFDIR else { return [start: FileInfo.bytes(root)] }
        var counted: [Int: Int64] = [:]
        // The listed folders above the one being visited, deepest last. The walk goes depth first, so
        // a folder that isn't above the next one is done with.
        var trail: [(folder: String, line: Int)] = []
        FolderWalker.walk(root) { folder, entries in
            while let last = trail.last, !isSameOrInside(folder, last.folder) { trail.removeLast() }
            if let line = layout.owners[folder] { trail.append((folder, line)) }
            let current = trail.last?.line ?? start
            let hasListed = layout.holders.contains(folder)
            for entry in entries where entry.kind != .folder {
                let line = hasListed ? layout.owners[folder + "/" + entry.name] ?? current : current
                counted[line, default: 0] += entry.bytes
            }
        }
        return counted
    }

    static func isSameOrInside(_ path: String, _ folder: String) -> Bool {
        path == folder || path.hasPrefix(folder == "/" ? folder : folder + "/")
    }

    // MARK: Who owns what

    /// Every listed folder and file that is on this Mac, with the line it counts for.
    private struct Layout: Sendable {
        struct Line: Sendable {
            /// The app's place in the list.
            let app: Int
            /// Nil for "Everything else".
            let part: KnownApp.Part?
            /// The line it lies in, which gets it when it comes to less than `minimum`.
            let within: Int?
            let minimum: Int64
            /// As listed. What is counted is where they lead.
            let paths: [String]
        }

        let known: [KnownApp]
        /// Every app's "Everything else" comes first, so an app and that line have the same index.
        private(set) var lines: [Line] = []
        /// From a path to its line. The deepest one above a file is the file's.
        private(set) var owners: [String: Int] = [:]
        /// The folders with a listed path directly inside.
        private(set) var holders = Set<String>()
        private(set) var gaps: [Report.Gap] = []
        private let home: String
        private let containers: [String]
        private let device: dev_t?

        init(_ places: Places, _ known: [KnownApp]) {
            self.known = known
            let home = FileInfo.resolved(places.home) ?? places.home
            self.home = home
            containers = places.seesContainers ? [] : Set([home, places.home]).flatMap {
                [$0 + "/Library/Containers", $0 + "/Library/Group Containers"]
            }
            device = FileInfo.device(home)

            for (index, app) in known.enumerated() { add(index, nil, app.allFolders.flatMap(places.paths)) }
            let installed = Self.installedApps(in: places.applications)
            for (index, app) in known.enumerated() {
                let own = installed.filter { found in app.bundleIDs.contains { $0.caseInsensitiveCompare(found.id) == .orderedSame } }
                for (path, _) in own {
                    // Two apps of one maker, such as an app and its editor, keep their names.
                    let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
                    add(index, KnownApp.Part(kind: .app, title: "\(name) app", note: "The app itself."), [path])
                }
                if app.usesContainer, !own.isEmpty, !places.seesContainers {
                    gaps.append(Report.Gap(id: app.id, name: app.name, reason: .needsFullDiskAccess, path: nil))
                }
            }
            // After every app's folders, because a part is the more specific: `.gemini` is Gemini's, and
            // `.gemini/antigravity/brain` holds Antigravity's chats.
            for (index, app) in known.enumerated() {
                for part in app.allParts { add(index, part, part.folders.flatMap(places.paths)) }
                let kegs = places.homebrew.flatMap { brew in app.homebrew.flatMap { ["\(brew)/Caskroom/\($0)", "\(brew)/Cellar/\($0)"] } }
                add(index, KnownApp.Part(kind: .programs, title: "From Homebrew",
                                         note: "Installed with Homebrew. brew cleanup removes its old versions."), kegs)
            }
            addModels(places)
            holders = Set(owners.keys.map { ($0 as NSString).deletingLastPathComponent })
        }

        /// A line for each downloaded model, with the way its own tool removes it.
        private mutating func addModels(_ places: Places) {
            func add(to id: String, _ models: [DownloadedModel], _ note: ([String]) -> String) {
                guard let index = known.firstIndex(where: { $0.id == id }) else { return }
                for model in models {
                    self.add(index, KnownApp.Part(kind: .models, title: model.names.joined(separator: ", "), note: note(model.names)),
                             model.paths, minimum: Footprint.modelMinimum)
                }
            }
            for folder in places.paths(for: ".ollama/models") where canOpen(folder) {
                add(to: "ollama", Models.ollama(in: folder)) { "To remove it: ollama rm \($0.joined(separator: " "))" }
            }
            for folder in places.paths(for: ".cache/huggingface/hub") where canOpen(folder) {
                add(to: "huggingface", Models.huggingFace(in: folder)) {
                    "It downloads again when a program needs it. To remove it: hf cache rm \($0.joined(separator: " "))"
                }
            }
            let lmStudio = Models.lmStudioFolder(home: places.home)
            if let real = FileInfo.resolved(lmStudio), canOpen(real) {
                add(to: "lmstudio", Models.lmStudio(in: lmStudio)) { _ in "To remove it, open My Models in LM Studio." }
            }
            for folder in places.paths(for: ".cache/whisper") where canOpen(folder) {
                add(to: "whisper", Models.whisper(in: folder)) { _ in "Whisper downloads it again the next time you use it." }
            }
        }

        private mutating func add(_ app: Int, _ part: KnownApp.Part?, _ paths: [String], minimum: Int64 = Footprint.minimum) {
            var kept: [String] = []
            var within: Int?
            for path in paths where !kept.contains(path) {
                guard let real = reachable(path, of: app) else { continue }
                // It can lie in a folder of another app's, as an editor's add-ons do.
                if within == nil, let above = line(above: real), lines[above].app == app { within = above }
                owners[real] = lines.count
                kept.append(path)
            }
            guard part == nil || !kept.isEmpty else { return }
            lines.append(Line(app: app, part: part, within: part == nil ? nil : within ?? app, minimum: minimum, paths: kept))
        }

        /// Not in a container that macOS would ask about, and not the home folder or one above it, which
        /// can't be an app's own, whatever a link or a setting says.
        private func canOpen(_ path: String) -> Bool {
            !containers.contains { isSameOrInside(path, $0) } && !isSameOrInside(home, path)
        }

        /// Where a listed path leads, if that is a place to count on this disk.
        private mutating func reachable(_ path: String, of app: Int) -> String? {
            guard canOpen(path), let real = FileInfo.resolved(path), canOpen(real) else { return nil }
            guard FileInfo.device(real) == device else {
                // Once for a folder, not again for each one inside it.
                if !gaps.contains(where: { $0.path.map { isSameOrInside(path, $0) } ?? false }) {
                    gaps.append(Report.Gap(id: known[app].id, name: known[app].name, reason: .onAnotherDisk, path: path))
                }
                return nil
            }
            return real
        }

        /// The line of the listed path that is `path` or the deepest one above it.
        private func line(above path: String) -> Int? {
            var path = path
            while path.count > 1 {
                if let line = owners[path] { return line }
                path = (path as NSString).deletingLastPathComponent
            }
            return nil
        }

        /// The listed paths that aren't inside another, so walking them meets every file once.
        var roots: [String] {
            owners.keys.filter { line(above: ($0 as NSString).deletingLastPathComponent) == nil }.sorted()
        }

        /// The apps in `folders` and in their subfolders one level down, where some installers put theirs.
        private static func installedApps(in folders: [String]) -> [(path: String, id: String)] {
            func contents(_ folder: String) -> [String] {
                ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
                    .filter { !$0.hasPrefix(".") }.sorted().map { folder + "/" + $0 }
                    .filter { FileInfo.kind($0) == S_IFDIR }
            }
            return folders.flatMap(contents)
                .flatMap { $0.hasSuffix(".app") ? [$0] : contents($0).filter { $0.hasSuffix(".app") } }
                .compactMap { path in
                    let info = NSDictionary(contentsOfFile: path + "/Contents/Info.plist")
                    return (info?["CFBundleIdentifier"] as? String).map { (path, $0) }
                }
        }

        // MARK: The lines, once they are counted

        func apps(_ counted: [Int64]) -> [Report.App] {
            var bytes = counted
            // From the last, so what is too small moves up as far as it has to.
            for (number, line) in lines.enumerated().reversed() {
                guard let within = line.within, line.part?.kind != .app, bytes[number] < line.minimum else { continue }
                bytes[within] += bytes[number]
                bytes[number] = 0
            }
            return known.enumerated().compactMap { index, app in
                var parts = lines.enumerated().compactMap { number, line -> Report.Part? in
                    guard line.app == index, let part = line.part, bytes[number] > 0 else { return nil }
                    return Report.Part(kind: part.kind, title: part.title, note: part.note, bytes: bytes[number], paths: line.paths)
                }
                let rest = bytes[index]
                if rest >= minimum || parts.isEmpty {
                    parts.append(Report.Part(kind: .other, title: parts.isEmpty ? "Everything it keeps" : "Everything else",
                                             note: app.rest, bytes: rest, paths: lines[index].paths))
                } else if let biggest = parts.indices.max(by: { parts[$0].bytes < parts[$1].bytes }) {
                    // Too little for a line, but still counted.
                    let part = parts[biggest]
                    parts[biggest] = Report.Part(kind: part.kind, title: part.title, note: part.note, bytes: part.bytes + rest,
                                                 paths: part.paths)
                }
                let found = Report.App(id: app.id, name: app.name, parts: parts)
                return found.bytes >= minimum ? found : nil
            }
        }
    }
}
