import Darwin
import Foundation

/// A downloaded model by its name, or several that share a big file, which goes only when they all do.
/// Ollama often has one model under two names, such as `llama3.2:3b` and `llama3.2:latest`.
struct DownloadedModel: Equatable {
    let names: [String]
    let paths: [String]
}

/// Reads the lists in which Ollama, Hugging Face, LM Studio and Whisper name the models they
/// downloaded. The models themselves are never opened.
enum Models {
    /// Files smaller than this don't tie two models together: many share a license or a template.
    static let sharedFileMinimum: Int64 = 10_000_000

    private struct Entry {
        let name: String
        /// What only it has.
        var own: [String] = []
        /// Files another model may use as well.
        var files: Set<String> = []
    }

    /// One line for each model, or for all that share a big file. A small file that several use is in none.
    private static func grouped(_ models: [Entry]) -> [DownloadedModel] {
        let models = models.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var users: [String: [Int]] = [:]
        for (index, model) in models.enumerated() {
            for file in model.files { users[file, default: []].append(index) }
        }
        var group = Array(models.indices)
        func first(_ index: Int) -> Int { group[index] == index ? index : first(group[index]) }
        for (file, users) in users where users.count > 1 && FileInfo.bytes(file) >= sharedFileMinimum {
            for user in users.dropFirst() {
                let (a, b) = (first(users[0]), first(user))
                group[max(a, b)] = min(a, b)
            }
        }
        return Dictionary(grouping: models.indices, by: first).sorted { $0.key < $1.key }.map { _, members in
            let files = members.reduce(into: Set<String>()) { $0.formUnion(models[$1].files) }
                .filter { users[$0]!.allSatisfy(members.contains) }
            return DownloadedModel(names: members.map { models[$0].name }, paths: members.flatMap { models[$0].own } + files.sorted())
        }
    }

    // MARK: Ollama

    /// A manifest, or a list of manifests for different engines. A manifest in a list can be there in
    /// full, or only by the digest of the file in `blobs` that holds it.
    private struct Manifest: Decodable {
        struct Layer: Decodable { let digest: String? }
        let digest: String?
        let config: Layer?
        let layers: [Layer]?
        let manifests: [Manifest]?
    }

    /// Ollama's `models` folder. Each name has a manifest, which lists the files it uses in `blobs`, at
    /// `<host>/<namespace>/<model>/<tag>` in one of two folders, an older and a newer one. The same
    /// model can be in both, and is one model.
    static func ollama(in folder: String) -> [DownloadedModel] {
        var models: [String: Entry] = [:]
        for root in ["\(folder)/manifests", "\(folder)/manifests-v2"] {
            for parts in files(fourFoldersInto: root) {
                let path = ([root] + parts).joined(separator: "/")
                guard let data = FileManager.default.contents(atPath: path),
                      let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { continue }
                let name = ollamaName(parts)
                models[name, default: Entry(name: name)].files.formUnion(files(usedBy: manifest, in: folder + "/blobs"))
            }
        }
        return grouped(Array(models.values))
    }

    /// Every layer and config a manifest needs, those of the manifests it lists, and these themselves.
    private static func files(usedBy manifest: Manifest, in blobs: String, depth: Int = 0) -> Set<String> {
        var digests = ([manifest.config] + (manifest.layers ?? [])).compactMap { $0?.digest }
        var found = Set<String>()
        for child in manifest.manifests ?? [] where depth < 4 {
            digests += [child.digest].compactMap { $0 }
            found.formUnion(files(usedBy: child, in: blobs, depth: depth + 1))
            guard child.layers == nil, let digest = child.digest, let name = blobName(digest),
                  let data = FileManager.default.contents(atPath: "\(blobs)/\(name)"),
                  let listed = try? JSONDecoder().decode(Manifest.self, from: data) else { continue }
            found.formUnion(files(usedBy: listed, in: blobs, depth: depth + 1))
        }
        return found.union(digests.compactMap(blobName).map { "\(blobs)/\($0)" })
    }

    /// "sha256:9f86…" is kept as `sha256-9f86…`. Nil for anything that isn't a digest, so that no
    /// manifest can name a file outside `blobs`.
    private static func blobName(_ digest: String) -> String? {
        let hex = digest.lowercased().dropFirst("sha256:".count)
        return digest.lowercased().hasPrefix("sha256") && isHex(hex, count: 64) ? "sha256-" + hex : nil
    }

    /// The name as `ollama list` writes it: "llama3.2:3b", or "hf.co/unsloth/gemma-3:Q4_K_M".
    private static func ollamaName(_ parts: [String]) -> String {
        let host = parts[0].replacingOccurrences(of: "%3A", with: ":", options: .caseInsensitive)
        let model = "\(parts[2]):\(parts[3])"
        // The older folder calls Ollama's own library registry.ollama.ai, the newer one ollama.com.
        guard ["registry.ollama.ai", "ollama.com"].contains(host) else { return "\(host)/\(parts[1])/\(model)" }
        return parts[1] == "library" ? model : "\(parts[1])/\(model)"
    }

    /// The paths, in parts, of the files exactly four folders into `root`.
    private static func files(fourFoldersInto root: String) -> [[String]] {
        var level: [[String]] = [[]]
        for depth in 1...4 {
            level = level.flatMap { parts in
                let folder = ([root] + parts).joined(separator: "/")
                return names(in: folder).filter { (FileInfo.kind("\(folder)/\($0)") == S_IFDIR) == (depth < 4) }.map { parts + [$0] }
            }
        }
        return level
    }

    // MARK: Hugging Face

    /// Hugging Face's `hub` folder. Each model, dataset or app has a folder of its own, and a file that
    /// several of them use can be kept once in `hub/blobs`, with a link in each. Named the way
    /// Hugging Face's own `hf cache` does: "model/org/name".
    static func huggingFace(in hub: String) -> [DownloadedModel] {
        let kinds = ["models--": "model/", "datasets--": "dataset/", "spaces--": "space/"]
        return grouped(names(in: hub).compactMap { folder -> Entry? in
            guard let (start, kind) = kinds.first(where: { folder.hasPrefix($0.key) }), folder.count > start.count,
                  FileInfo.kind("\(hub)/\(folder)") == S_IFDIR else { return nil }
            let blobs = "\(hub)/\(folder)/blobs"
            let shared = names(in: blobs).compactMap { sharedFile(at: "\(blobs)/\($0)", in: hub + "/blobs") }
            return Entry(name: kind + folder.dropFirst(start.count).replacingOccurrences(of: "--", with: "/"),
                         own: ["\(hub)/\(folder)"], files: Set(shared))
        })
    }

    /// The shared file that a link in a model's `blobs` points to, `<two letters>/<hash>`.
    private static func sharedFile(at link: String, in shared: String) -> String? {
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: link) else { return nil }
        let parts = target.split(separator: "/").suffix(2)
        guard parts.count == 2, isHex(parts.last!, count: 64), parts.last!.hasPrefix(parts.first!) else { return nil }
        return "\(shared)/\(parts.joined(separator: "/"))"
    }

    // MARK: LM Studio

    /// LM Studio's own folder, found the way its tools find it: where a file in the home folder says,
    /// else its older place if that is still there, else `~/.lmstudio`. Its models are in there, or in a
    /// folder the user chose.
    static func lmStudioFolder(home: String) -> String {
        let pointer = (try? String(contentsOfFile: home + "/.lmstudio-home-pointer", encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let older = home + "/.cache/lm-studio"
        let own = pointer.flatMap { $0.hasPrefix("/") ? $0 : nil } ?? (FileInfo.kind(older) == nil ? home + "/.lmstudio" : older)
        guard let data = FileManager.default.contents(atPath: own + "/settings.json"),
              let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chosen = settings["downloadsFolder"] as? String, chosen.hasPrefix("/"), chosen.count > 1
        else { return own + "/models" }
        return chosen.hasSuffix("/") ? String(chosen.dropLast()) : chosen
    }

    /// `<publisher>/<model>` folders with a model's weights in them. The user can point LM Studio at any
    /// folder, so one without weights isn't taken for a model.
    static func lmStudio(in folder: String) -> [DownloadedModel] {
        names(in: folder).flatMap { publisher in
            names(in: "\(folder)/\(publisher)").compactMap { name in
                let path = "\(folder)/\(publisher)/\(name)"
                let hasWeights = names(in: path).contains {
                    ["gguf", "safetensors", "npz"].contains(($0 as NSString).pathExtension.lowercased())
                }
                return hasWeights ? DownloadedModel(names: ["\(publisher)/\(name)"], paths: [path]) : nil
            }
        }
    }

    // MARK: Whisper

    /// OpenAI's Whisper keeps one file for each size of its model, such as `large-v3.pt`.
    static func whisper(in folder: String) -> [DownloadedModel] {
        names(in: folder).filter { $0.hasSuffix(".pt") }.map {
            DownloadedModel(names: [String($0.dropLast(".pt".count))], paths: ["\(folder)/\($0)"])
        }
    }

    // MARK: Files

    private static func names(in folder: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
    }

    private static func isHex(_ text: some StringProtocol, count: Int) -> Bool {
        text.utf8.count == count && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
