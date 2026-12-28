import Foundation
import Testing
@testable import AiduCore

@Suite struct CommandTests {
    static func ids(_ arguments: String...) -> [String]? {
        guard case .run(let command) = Command.parse(arguments) else { return nil }
        return command.apps?.map(\.id)
    }

    @Test func understandsWhatPeopleType() {
        #expect(Command.parse([]) == .run(Command()))
        #expect(Command.parse(["--json"]) == .run(Command(output: .json)))
        #expect(Command.parse(["--share"]) == .run(Command(output: .share)))
        #expect(Command.parse(["--all"]) == .run(Command(apps: [])))
        #expect(Command.parse(["--help"]) == .help && Command.parse(["claude", "-h"]) == .help)
        #expect(Command.parse(["--version"]) == .version)
        #expect(Self.ids("claude") == ["claude"])
        #expect(Self.ids("Claude", "Code") == ["claude"])
        #expect(Self.ids("codex") == ["chatgpt"])
        #expect(Self.ids("lm", "studio") == ["lmstudio"] && Self.ids("LM-Studio") == ["lmstudio"])
        #expect(Self.ids("claude", "cursor") == ["claude", "cursor"])
        #expect(Self.ids("apple") == ["apple-intelligence"])
        #expect(Self.ids("antig") == ["antigravity"])
        #expect(Self.ids("macwhisper") == ["macwhisper"] && Self.ids("whisper") == ["whisper"])
    }

    @Test func saysWhatItDoesntKnow() {
        guard case .mistake(let app) = Command.parse(["photoshop"]) else { Issue.record("should be a mistake"); return }
        #expect(app.hasPrefix("aidu doesn't know photoshop. It knows Claude, ChatGPT and Codex, "))
        #expect(Command.parse(["--delete"]) == .mistake("There is no option --delete. Try aidu --help."))
        #expect(Command.parse(["-"]) != .run(Command()) && Command.parse([" "]) != .run(Command()))
    }

    // MARK: What it prints

    static let report = Report(apps: [
        Report.App(id: "claude", name: "Claude", parts: [
            Report.Part(kind: .virtualMachine, title: "Virtual machine", note: "What Cowork runs in. Files kept only inside it are lost.",
                        bytes: 12_200_000_000, paths: ["/Users/me/Library/Application Support/Claude/vm_bundles"]),
            Report.Part(kind: .cache, title: "Web cache", note: "It makes them again.", bytes: 1_240_000_000,
                        paths: (1...6).map { "/Users/me/cache\($0)" }),
        ]),
        Report.App(id: "ollama", name: "Ollama", parts: [
            Report.Part(kind: .models, title: "secret-project:7b", note: "To remove it: ollama rm secret-project:7b", bytes: 480_400_000,
                        paths: ["/Users/me/.ollama/models/blobs/sha256-1"]),
        ]),
    ], diskBytes: 494_000_000_000, freeBytes: 15_000_000_000)

    static func style(color: Bool = false, width: Int = 60, hints: Bool = false) -> Text {
        Text(home: "/Users/me", hasColor: color, width: width, hasHints: hints, locale: Locale(identifier: "en_US"))
    }

    @Test func theOverviewReadsLikeThis() {
        #expect(Self.style().overview(Self.report) == """
            AI takes 13.9 GB on this Mac, 3% of its disk. 15.0 GB is free.

              Claude  13.4 GB  ████████████████████████████████████████
              Ollama   480 MB  █▍

            1.2 GB of it is caches and temporary files.
            """)
    }

    @Test func oneAppReadsLikeThis() throws {
        let command = Command(apps: KnownApp.matching("claude"))
        #expect(try command.text(for: Self.report, in: Self.style()) == """
            Claude takes 13.4 GB.

              12.2 GB  Virtual machine
                       What Cowork runs in. Files kept only inside it
                       are lost.
                       ~/Library/Application Support/Claude/vm_bundles

               1.2 GB  Web cache
                       It makes them again.
                       ~/cache1
                       ~/cache2
                       ~/cache3
                       ~/cache4
                       and 2 more
            """)
    }

    @Test func whatIsMeantForPostingNamesAppsAndNothingElse() throws {
        let text = try Command(output: .share).text(for: Self.report, in: Self.style(color: true, hints: true))
        #expect(text == """
            AI takes 13.9 GB on my Mac:

            Claude 13.4 GB
            Ollama 480 MB

            Measured with aidu: https://github.com/Suman085/aidu
            """)
        // Not "AI takes 480 MB" when it's one app of several.
        let one = try Command(output: .share, apps: KnownApp.matching("ollama")).text(for: Self.report, in: Self.style())
        #expect(one.hasPrefix("On my Mac:\n\nOllama 480 MB\n\nMeasured"))
    }

    @Test func hintsAndColorsAreForPeople() {
        let plain = Self.style().overview(Self.report)
        #expect(!plain.contains("mopup") && !plain.contains("\u{1B}"))
        let full = Self.style(color: true, width: 80, hints: true).overview(Self.report)
        #expect(full.contains("https://mopup.online/?ref=aidu") && full.contains("aidu claude") && full.contains("\u{1B}[1m"))
        let lines = full.replacing(/\u{1B}\[\d+m/, with: "").split(separator: "\n")
        #expect(lines.allSatisfy { $0.count <= 80 }, "\(lines.filter { $0.count > 80 })")
    }

    @Test func smallAppsShareALine() {
        func apps(_ megabytes: [Int64]) -> [Report.App] {
            megabytes.enumerated().map { number, megabytes in
                Report.App(id: "\(number)", name: "App \(number)", parts: [
                    Report.Part(kind: .other, title: "", note: "", bytes: megabytes * 1_000_000, paths: []),
                ])
            }
        }
        #expect(Self.style().overview(Report(apps: apps([20_000, 9_000, 250, 150, 100]))) == """
            AI takes 29.5 GB on this Mac.

              App 0   20.0 GB  ████████████████████████████████████████
              App 1    9.0 GB  ██████████████████
              3 more   500 MB  █
            """)
        // One or two can have their own.
        #expect(Self.style().overview(Report(apps: apps([20_000, 9_000, 200, 150]))).contains("App 3"))
    }

    @Test func saysWhatItCouldntCount() throws {
        var report = Self.report
        report.notCounted = [
            Report.Gap(id: "drawthings", name: "Draw Things", reason: .needsFullDiskAccess, path: nil),
            Report.Gap(id: "ollama", name: "Ollama", reason: .onAnotherDisk, path: "/Users/me/.ollama/models"),
            Report.Gap(id: "apple-intelligence", name: "Apple Intelligence", reason: .sizeUnknown, path: nil),
        ]
        let text = Self.style(width: 100).overview(report)
        #expect(text.contains("Not counted: what Draw Things keeps, which macOS shows only to programs with Full Disk Access."))
        #expect(text.contains("Not counted: ~/.ollama/models, which is on another disk."))
        #expect(text.contains("Not counted: Apple Intelligence. It is on this Mac"))
        let one = try Command(apps: KnownApp.matching("cursor")).text(for: report, in: Self.style())
        #expect(one == "Cursor takes nothing worth naming on this Mac.")
        #expect(try Command(apps: KnownApp.matching("draw things")).text(for: report, in: Self.style()).hasPrefix("Not counted: what Draw"))
        #expect(Self.style().overview(Report(apps: [])) == "No AI app takes any space worth naming on this Mac.")
    }

    @Test func otherProgramsGetBytesAndPaths() throws {
        let text = try Command(output: .json, apps: KnownApp.matching("ollama")).text(for: Self.report, in: Self.style(color: true))
        let json = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(json["version"] as? String == version && json["bytes"] as? Int == 480_400_000)
        #expect(json["diskBytes"] as? Int == 494_000_000_000 && json["freeBytes"] as? Int == 15_000_000_000)
        let app = try #require((json["apps"] as? [[String: Any]])?.first)
        let part = try #require((app["parts"] as? [[String: Any]])?.first)
        #expect(app["id"] as? String == "ollama" && part["kind"] as? String == "models")
        #expect(part["paths"] as? [String] == ["/Users/me/.ollama/models/blobs/sha256-1"])
    }
}

/// The list is long and written by hand, so check that it holds together.
@Suite struct KnownAppsTests {
    @Test func everyFolderBelongsToOneAppAndOneLine() {
        var owners: [String: String] = [:]
        for app in KnownApp.all {
            for (line, folders) in [("the rest", Array(Set(app.allFolders)))] + app.allParts.map({ ($0.title, $0.folders) }) {
                for folder in folders {
                    #expect(!folder.hasPrefix("/") && !folder.hasPrefix("~") && !folder.hasSuffix("/"), "\(app.name): \(folder)")
                    #expect(!folder.dropLast().contains("*"), "\(folder): only the end of a name can be left open")
                    let owner = "\(app.name), \(line)"
                    if let other = owners.updateValue(owner, forKey: folder) { Issue.record("\(folder) is both \(other) and \(owner)") }
                }
            }
        }
    }

    @Test func namesAndIdsAreTheirOwn() {
        #expect(Set(KnownApp.all.map(\.id)).count == KnownApp.all.count)
        #expect(Set(KnownApp.all.map(\.name)).count == KnownApp.all.count)
        for app in KnownApp.all {
            #expect(KnownApp.matching(app.id).map(\.id) == [app.id] && KnownApp.matching(app.name).map(\.id) == [app.id], "\(app.name)")
            for alias in app.aliases { #expect(KnownApp.matching(alias).map(\.id) == [app.id], "\(alias)") }
            #expect(Set(app.allParts.map(\.title)).count == app.allParts.count, "\(app.name) has two lines with one name")
            for text in app.allParts.map(\.note) + [app.rest] { #expect(text.hasSuffix(".") && !text.contains("  "), "\(app.name): \(text)") }
        }
    }

    @Test func theReadmeNamesThemAll() throws {
        let readme = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("README.md"), encoding: .utf8)
        let missing = KnownApp.all.map(\.name).filter { !readme.contains($0) }
        #expect(missing.isEmpty, "The README doesn't name \(missing)")
        // Those, Apple Intelligence, and less the four that its first line names.
        #expect(readme.contains("Claude, ChatGPT, Cursor, Ollama and \(KnownApp.all.count + 1 - 4) more"))
    }
}
