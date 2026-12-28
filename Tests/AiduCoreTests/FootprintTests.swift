import Darwin
import Foundation
import Testing
@testable import AiduCore

@Suite struct FootprintTests {
    static let support = TempHome.support

    @Test func splitsAnAppIntoLinesThatAddUp() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.app("Claude", "com.anthropic.claudefordesktop", megabytes: 7)
        try home.write("\(Self.support)/Claude/vm_bundles/claudevm.bundle/rootfs.img", megabytes: 30)
        try home.write("\(Self.support)/Claude/scratch-workspaces/2026-12-25/report.html", megabytes: 6)
        try home.write("\(Self.support)/Claude/Cache.noindex/data", megabytes: 9)
        try home.write("\(Self.support)/Claude/Code Cache/data", megabytes: 1)
        try home.write("\(Self.support)/Claude/config.json", megabytes: 1)
        try home.write(".claude/projects/-Users-me/a.jsonl", megabytes: 8)
        try home.write(".claude/plugins/a.bin", megabytes: 10)
        try home.write("tmp/claude-\(getuid())/scratchpad/a.png", megabytes: 5)
        try home.write("tmp/something-else", megabytes: 9)

        let report = home.measure()
        let claude = try #require(report.apps.first)
        #expect(report.apps.count == 1 && claude.name == "Claude")
        #expect(claude.parts.map(\.title) == [
            "Virtual machine", "Everything else", "Web cache", "Claude Code conversations", "Claude app", "Working folders",
            "Temporary files",
        ])
        for (part, megabytes) in zip(claude.parts, [30, 11, 10, 8, 7, 6, 5]) {
            #expect(isAbout(part.bytes, megabytes), "\(part.title) is \(part.bytes)")
        }
        #expect(isAbout(claude.bytes, 77) && report.bytes == claude.bytes)
        #expect(isAbout(report.disposableBytes, 15))
        #expect(claude.parts[2].paths == ["Cache.noindex", "Code Cache"].map { home.full("\(Self.support)/Claude/\($0)") })
        #expect((report.diskBytes ?? 0) > (report.freeBytes ?? 0))
    }

    @Test func aFolderInsideAnothersCountsForTheAppThatNamesIt() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write(".gemini/settings.bin", megabytes: 6)
        try home.write(".gemini/antigravity/conversations/a.db", megabytes: 9)
        // MacPaw's Gemini, a duplicate finder, has nothing to do with Google's.
        try home.app("Gemini 2", "com.macpaw.site.Gemini2", megabytes: 8)
        let apps = home.measure().apps
        #expect(apps.map(\.name) == ["Antigravity", "Gemini"])
        #expect(isAbout(apps[0].bytes, 9) && isAbout(apps[1].bytes, 6))
        #expect(apps[0].parts.map(\.title) == ["Chats"])
    }

    @Test func anAddOnCountsForTheAppThatMakesItInEveryEditor() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write(".cursor/extensions/anthropic.claude-code-2.1.0-darwin-arm64/claude", megabytes: 9)
        try home.write(".vscode/extensions/anthropic.claude-code-2.0.0-darwin-arm64/claude", megabytes: 8)
        try home.write(".vscode/extensions/redhat.java-1.59.0/server.jar", megabytes: 7)
        try home.write(".cursor/extensions/redhat.java-1.59.0/server.jar", megabytes: 6)
        try home.write("\(Self.support)/Code/User/globalStorage/saoudrizwan.claude-dev/tasks/1.json", megabytes: 10)
        let apps = home.measure().apps
        #expect(apps.map(\.name) == ["Claude", "Cline", "Cursor"])
        #expect(isAbout(apps[0].bytes, 17) && apps[0].parts.map(\.kind) == [.addOns] && apps[0].parts[0].paths.count == 2)
        #expect(isAbout(apps[1].bytes, 10) && apps[1].parts.map(\.kind) == [.chats])
        // VS Code isn't an AI app, but Cursor is.
        #expect(isAbout(apps[2].bytes, 6) && apps[2].parts.map(\.title) == ["Extensions"])
    }

    @Test func countsWhatHomebrewInstalled() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write("brew/Caskroom/claude-code/2.1.0/claude", megabytes: 9)
        try home.write("brew/Cellar/ollama/0.9.0/bin/ollama", megabytes: 7)
        try home.write("brew/Cellar/wget/1.0/bin/wget", megabytes: 7)
        let apps = home.measure().apps
        #expect(apps.map(\.name) == ["Claude", "Ollama"] && apps.flatMap(\.parts).map(\.title) == ["From Homebrew", "From Homebrew"])
    }

    @Test func countsAFileWithTwoNamesOnce() throws {
        let home = try TempHome()
        defer { home.remove() }
        let first = try home.write(".antigravity/extensions/a.bin", megabytes: 9)
        try home.folder(".antigravity-ide/extensions")
        try FileManager.default.linkItem(atPath: first, toPath: home.full(".antigravity-ide/extensions/a.bin"))
        #expect(isAbout(home.measure().bytes, 9))
    }

    @Test func copiesThatShareTheirSpaceCountOnce() throws {
        let home = try TempHome()
        defer { home.remove() }
        // Two agents' worktrees and the project itself, with one package that Bun put in all three.
        let package = try home.write("Projects/shop/node_modules/react.bin", megabytes: 18)
        for folder in [".codex/worktrees/a/node_modules", ".codex/worktrees/b/node_modules"] {
            try home.folder(folder)
            try #require(clonefile(package, home.full(folder) + "/react.bin", 0) == 0)
        }
        let app = try #require(home.measure().apps.first)
        #expect(isAbout(app.bytes, 12), "\(app.bytes)")  // two thirds of it
        #expect(app.parts.map(\.title) == ["Worktrees"])
    }

    @Test func followsAFolderThatWasMoved() throws {
        let home = try TempHome()
        defer { home.remove() }
        // With a link, as people do with their settings, and with the app's own setting.
        try home.write("dotfiles/claude/projects/a.jsonl", megabytes: 8)
        try home.link(".claude", to: home.full("dotfiles/claude"))
        try home.write("AI/huggingface/hub/models--org--small/blobs/a", megabytes: 7)
        try home.write("AI/ollama/blobs/sha256-0", megabytes: 6)
        let report = home.measure(environment: ["HF_HOME": home.full("AI/huggingface"), "OLLAMA_MODELS": "~/AI/ollama/"])
        #expect(report.apps.map(\.name) == ["Claude", "Hugging Face", "Ollama"])
        #expect(report.apps[0].parts.map(\.title) == ["Claude Code conversations"])
        #expect(report.apps[0].parts[0].paths == [home.full(".claude/projects")])
        #expect(report.apps[1].parts[0].paths == [home.full("AI/huggingface/hub")])
        #expect(isAbout(report.bytes, 21))
    }

    @Test func aSettingWithTheUsualFolderCountsItOnce() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write(".codex/sessions/a.jsonl", megabytes: 8)
        let report = home.measure(environment: ["CODEX_HOME": home.full(".codex"), "CLAUDE_CONFIG_DIR": "", "HF_HOME": "/"])
        #expect(isAbout(report.bytes, 8) && report.apps[0].parts[0].paths == [home.full(".codex/sessions")])
    }

    @Test func aFolderThatIsTooMuchToBeAnAppsIsLeftOut() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write("Documents/thesis/figures.bin", megabytes: 9)
        try home.write("Pictures/2026/holiday.gguf", megabytes: 9)
        try home.link(".claude", to: home.path)
        try home.write(".lmstudio/settings.json", text: "{\"downloadsFolder\": \"\(home.path)\"}")
        #expect(home.measure(environment: ["HF_HOME": home.path, "TORCH_HOME": home.path + "/"]).apps.isEmpty)
    }

    @Test func knowsWhatIsInsideWhat() {
        #expect(Footprint.isSameOrInside("/a/b", "/a/b") && Footprint.isSameOrInside("/a/b/c", "/a/b"))
        #expect(!Footprint.isSameOrInside("/a/bc", "/a/b") && !Footprint.isSameOrInside("/a", "/a/b"))
        #expect(Footprint.isSameOrInside("/a", "/") && !Footprint.isSameOrInside("/", "/a"))
    }

    @Test func saysOnceWhatIsOnAnotherDisk() throws {
        let home = try TempHome()
        defer { home.remove() }
        let disk = TempHome.otherDisk
        try #require(FileInfo.device(disk) != FileInfo.device(home.path))
        try home.link(".gemini", to: disk)
        let report = home.measure(environment: ["OLLAMA_MODELS": disk])
        #expect(report.apps.isEmpty && report.notCounted == [
            Report.Gap(id: "gemini", name: "Gemini", reason: .onAnotherDisk, path: home.full(".gemini")),
            Report.Gap(id: "ollama", name: "Ollama", reason: .onAnotherDisk, path: disk),
        ])
    }

    @Test func leavesContainersAloneWithoutFullDiskAccess() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.app("Draw Things", "com.liuliu.draw-things", megabytes: 6)
        try home.write("Library/Containers/com.liuliu.draw-things/Data/model.ckpt", megabytes: 9)
        // A way around it: a listed folder that leads into a container.
        try home.write("Library/Containers/com.example/Data/a.jsonl", megabytes: 9)
        try home.link(".claude", to: home.full("Library/Containers/com.example/Data"))

        let all = home.measure()
        #expect(all.apps.map(\.name) == ["Draw Things", "Claude"] && isAbout(all.bytes, 24) && all.notCounted.isEmpty)
        let some = home.measure(seesContainers: false)
        #expect(some.apps.map(\.name) == ["Draw Things"] && isAbout(some.bytes, 6))
        #expect(some.notCounted == [Report.Gap(id: "drawthings", name: "Draw Things", reason: .needsFullDiskAccess, path: nil)])
    }

    @Test func smallLinesJoinTheRestOfTheirApp() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write(".cursor/extensions/a.bin", megabytes: 3)
        try home.write(".cursor/worktrees/a/b.bin", megabytes: 4)
        // Among Cursor's extensions, but Claude's, and too small to show for either.
        try home.write(".cursor/extensions/anthropic.claude-code-2.1.0/claude", megabytes: 2)
        let apps = home.measure().apps
        #expect(apps.map(\.name) == ["Cursor"] && apps[0].parts.map(\.title) == ["Everything it keeps"])
        #expect(isAbout(apps[0].bytes, 7))
    }

    @Test func aMacWithoutAIHasNothingToShow() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write(".cursor/argv.json")
        try home.write("Documents/notes.txt", megabytes: 9)
        #expect(home.measure().apps.isEmpty)
    }

    /// Whatever is on the Mac these tests run on, they only look.
    @Test func changesNothing() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write(".claude/projects/a.jsonl", megabytes: 6)
        try OllamaFixture(home: home).add("registry.ollama.ai/library/tiny/latest", ["tiny": 6])
        func state() throws -> [String: Date] {
            try FileManager.default.subpathsOfDirectory(atPath: home.path).reduce(into: [:]) {
                $0[$1] = try FileManager.default.attributesOfItem(atPath: home.full($1))[.modificationDate] as? Date
            }
        }
        let before = try state()
        #expect(home.measure().apps.count == 2)
        #expect(try state() == before)
    }
}

@Suite struct FolderWalkerTests {
    @Test func seesEveryFileWithItsSize() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write("a/one.bin", megabytes: 1)
        try home.write("a/b/c/two.txt")
        try home.write("empty/.keep", text: "")
        try home.link("a/link", to: home.full("a/one.bin"))
        // More than one buffer's worth of names.
        for number in 0..<900 { try home.write("many/\(String(repeating: "x", count: 100))\(number)") }

        var found: [String: Int64] = [:]
        FolderWalker.walk(home.path) { folder, entries in
            for entry in entries where entry.kind == .file { found[folder + "/" + entry.name] = entry.bytes }
        }
        let expected = FileManager.default.enumerator(atPath: home.path)!.compactMap { $0 as? String }.map(home.full)
            .filter { FileInfo.kind($0) == S_IFREG }
        #expect(expected.count == 903)
        #expect(found == Dictionary(uniqueKeysWithValues: expected.map { ($0, FileInfo.bytes($0)) }))
    }

    /// Adding up relies on it: once a folder is left, nothing in it comes later.
    @Test func finishesAFolderBeforeTheNext() throws {
        let home = try TempHome()
        defer { home.remove() }
        for file in ["a/b/1", "a/c/2", "a/c/d/3", "e/4", "f/g/5"] { try home.write(file) }
        var visited: [String] = []
        FolderWalker.walk(home.path) { folder, _ in visited.append(folder) }
        #expect(visited.count == 8 && visited[0] == home.path)
        for folder in visited {
            let inside = visited.indices.filter { Footprint.isSameOrInside(visited[$0], folder) }
            #expect(visited[inside[0]] == folder && inside.count == inside.last! - inside[0] + 1)
        }
    }
}
