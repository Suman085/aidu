import Foundation
import Testing
@testable import AiduCore

@Suite struct OllamaTests {
    @Test func namesModelsTheWayOllamaDoes() throws {
        let home = try TempHome()
        defer { home.remove() }
        let ollama = OllamaFixture(home: home)
        try ollama.add("registry.ollama.ai/library/llama3.2/3b", ["a": 0])
        try ollama.add("registry.ollama.ai/unsloth/gemma/latest", ["b": 0])
        try ollama.add("hf.co/org/model-GGUF/Q4_K_M", ["c": 0])
        try ollama.link("localhost%3A5000/library/own/latest", to: ollama.manifest(["d": 0]))
        try home.write(".ollama/models/manifests/registry.ollama.ai/library/llama3.2/.DS_Store")
        #expect(ollama.models.map(\.names) == [
            ["hf.co/org/model-GGUF:Q4_K_M"], ["llama3.2:3b"], ["localhost:5000/library/own:latest"], ["unsloth/gemma:latest"],
        ])
    }

    @Test func aModelInBothFoldersIsOneModel() throws {
        let home = try TempHome()
        defer { home.remove() }
        let ollama = OllamaFixture(home: home)
        try ollama.add("registry.ollama.ai/library/qwen3/8b", ["weights": 0])
        try ollama.link("ollama.com/library/qwen3/8b", to: ollama.manifest(["weights": 0]))
        #expect(ollama.models.map(\.names) == [["qwen3:8b"]])
    }

    @Test func namesThatShareABigFileAreOneLine() throws {
        let home = try TempHome()
        defer { home.remove() }
        let ollama = OllamaFixture(home: home)
        try ollama.add("registry.ollama.ai/library/llama3.2/3b", ["weights": 60, "license": 0])
        try ollama.add("registry.ollama.ai/library/llama3.2/latest", ["weights": 60, "license": 0])
        try ollama.add("registry.ollama.ai/library/phi4/latest", ["other weights": 51, "license": 0])
        try ollama.add("registry.ollama.ai/library/tiny/latest", ["tiny": 7])
        #expect(ollama.models.map(\.names) == [["llama3.2:3b", "llama3.2:latest"], ["phi4:latest"], ["tiny:latest"]])
        // The license belongs to several, so to no line of its own.
        #expect(ollama.models.map(\.paths.count) == [1, 1, 1])

        let app = try #require(home.measure().apps.first)
        #expect(app.parts.map(\.title) == ["llama3.2:3b, llama3.2:latest", "phi4:latest", "Other model files"])
        #expect(app.parts[0].note == "To remove it: ollama rm llama3.2:3b llama3.2:latest")
        #expect(isAbout(app.parts[0].bytes, 60) && isAbout(app.parts[1].bytes, 51) && isAbout(app.parts[2].bytes, 7))
    }

    @Test func aListOfManifestsHasTheFilesOfEachOneInIt() throws {
        let home = try TempHome()
        defer { home.remove() }
        let ollama = OllamaFixture(home: home)
        // One model for two engines. The second was never downloaded.
        let child = try ollama.link("ollama.com/library/child/latest", to: ollama.manifest(["mlx weights": 11]))
        let missing = OllamaFixture.digest(Data("never downloaded".utf8))
        let list = try JSONSerialization.data(withJSONObject: ["manifests": [["digest": child], ["digest": missing]]])
        try ollama.link("ollama.com/library/gemma4/latest", to: list)
        #expect(ollama.models.map(\.names) == [["child:latest", "gemma4:latest"]])
    }

    @Test(arguments: ["", "not json", "{}", "{\"layers\": [{\"digest\": \"sha256:../../id_ed25519\"}]}"])
    func aManifestThatCantBeReadNamesNoFiles(text: String) throws {
        let home = try TempHome()
        defer { home.remove() }
        let ollama = OllamaFixture(home: home)
        try ollama.add("registry.ollama.ai/library/llama3.2/3b", ["weights": 1])
        try home.write(".ollama/models/manifests/registry.ollama.ai/library/odd/latest", text: text)
        #expect(ollama.models.first?.names == ["llama3.2:3b"])
        #expect(ollama.models.dropFirst().flatMap(\.paths) == [])
    }
}

@Suite struct OtherModelsTests {
    @Test func huggingFaceModelsThatShareAFileAreOneLine() throws {
        let home = try TempHome()
        defer { home.remove() }
        let hub = ".cache/huggingface/hub"
        let hash = String(repeating: "ab", count: 32)
        try home.write("\(hub)/blobs/ab/\(hash)", megabytes: 60)
        try home.link("\(hub)/models--org--one/blobs/e1", to: "../../blobs/ab/\(hash)")
        try home.link("\(hub)/datasets--org--two/blobs/e2", to: "../../blobs/ab/\(hash)")
        try home.write("\(hub)/models--org--three/blobs/e3", megabytes: 55)
        try home.write("\(hub)/models--org--small/blobs/e4", megabytes: 6)
        // Not the shape of a shared file, so it is nobody's.
        try home.link("\(hub)/models--org--small/blobs/e5", to: "/etc/hosts")
        #expect(Models.huggingFace(in: home.full(hub)).map(\.names) == [
            ["dataset/org/two", "model/org/one"], ["model/org/small"], ["model/org/three"],
        ])

        let app = try #require(home.measure().apps.first)
        #expect(app.parts.map(\.title) == ["dataset/org/two, model/org/one", "model/org/three", "Smaller models"])
        #expect(app.parts[1].note.hasSuffix("hf cache rm model/org/three"))
        #expect(isAbout(app.parts[0].bytes, 60) && isAbout(app.bytes, 121))
    }

    @Test func findsLMStudiosModelsWhereTheUserPutThem() throws {
        let home = try TempHome()
        defer { home.remove() }
        #expect(Models.lmStudioFolder(home: home.path) == home.full(".lmstudio/models"))
        try home.folder(".cache/lm-studio")
        #expect(Models.lmStudioFolder(home: home.path) == home.full(".cache/lm-studio/models"))
        try home.write(".lmstudio-home-pointer", text: home.full("LM") + "\n")
        #expect(Models.lmStudioFolder(home: home.path) == home.full("LM/models"))
        try home.write("LM/settings.json", text: "{\"downloadsFolder\": \"\(home.full("Models"))/\"}")
        #expect(Models.lmStudioFolder(home: home.path) == home.full("Models"))

        try home.write("Models/org/one/one.gguf", megabytes: 60)
        try home.write("Models/other/holiday/photo.jpg", megabytes: 9)
        let apps = home.measure().apps
        #expect(apps.map(\.name) == ["LM Studio"] && apps[0].parts.map(\.title) == ["org/one"] && isAbout(apps[0].bytes, 60))
    }

    @Test func givesEachWhisperModelALine() throws {
        let home = try TempHome()
        defer { home.remove() }
        try home.write(".cache/whisper/large-v3.pt", megabytes: 60)
        try home.write(".cache/whisper/base.pt", megabytes: 6)
        let app = try #require(home.measure().apps.first)
        #expect(app.name == "Whisper" && app.parts.map(\.title) == ["large-v3", "Everything else"])
    }
}

@Suite struct AppleIntelligenceTests {
    static func asset(_ kind: String, _ size: Any, isHere: Bool = true, key: String = "_UnarchivedSize") -> [String: Any] {
        ["isPresentOnDevice": isHere, "metadata": ["AssetType": kind, key: size] as [String: Any]]
    }

    @Test func addsUpItsModelsAndNothingElse() throws {
        let json = try JSONSerialization.data(withJSONObject: ["SystemAssets": [
            Self.asset("com.apple.MobileAsset.UAF.FM.Overrides", 1_000),
            Self.asset("com.apple.MobileAsset.UAF.IF.Planner", "2000", key: "com.apple.UnifiedAssetFramework.UnarchivedSize"),
            Self.asset("com.apple.MobileAsset.UAF.FM.GenerativeModels", 5_000, isHere: false),
            Self.asset("com.apple.MobileAsset.UAF.Siri.Understanding", 7_000),
        ]])
        #expect(AppleIntelligence.bytes(inInventory: json) == 3_000)
    }

    @Test(arguments: ["", "[]", "{}", "{\"SystemAssets\": []}", "{\"SystemAssets\": [{\"isPresentOnDevice\": true}]}"])
    func doesNotGuess(json: String) {
        #expect(AppleIntelligence.bytes(inInventory: Data(json.utf8)) == nil)
    }

    @Test func saysSoWhenMacOSWont() {
        let report = Report(apps: [], diskBytes: 9, freeBytes: 1)
        let known = AppleIntelligence.added(to: report, bytes: 7, isOnThisMac: true)
        #expect(known.apps.map(\.bytes) == [7] && known.notCounted.isEmpty && known.diskBytes == 9 && known.freeBytes == 1)
        let unknown = AppleIntelligence.added(to: report, bytes: nil, isOnThisMac: true)
        #expect(unknown.apps.isEmpty && unknown.notCounted.map(\.reason) == [.sizeUnknown])
        #expect(AppleIntelligence.added(to: report, bytes: nil, isOnThisMac: false).notCounted.isEmpty)
    }

    @Test func onlyBelievesAProgramThatEndedWell() throws {
        let home = try TempHome()
        defer { home.remove() }
        func program(_ script: String) throws -> URL {
            let path = try home.write(UUID().uuidString, text: "#!/bin/sh\n" + script)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
            return URL(fileURLWithPath: path)
        }
        #expect(try AppleIntelligence.size(askedBy: program("[ \"$1\" = \(AppleIntelligence.sizeArgument) ] && echo 42")) == 42)
        #expect(try AppleIntelligence.size(askedBy: program("echo 42; exit 1")) == nil)
        #expect(try AppleIntelligence.size(askedBy: program("echo nonsense")) == nil)
        #expect(try AppleIntelligence.size(askedBy: program("exec sleep 30"), timeout: 0.5) == nil)
        #expect(AppleIntelligence.size(askedBy: URL(fileURLWithPath: home.full("nothing"))) == nil)
    }
}
