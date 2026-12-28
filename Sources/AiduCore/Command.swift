import Foundation

public let version = "1.0.0"

/// What someone typed after `aidu`.
public struct Command: Equatable, Sendable {
    public enum Output: Equatable, Sendable { case text, json, share }

    public var output = Output.text
    /// Part by part, for these apps or for all of them. Nil for the overview.
    public var apps: [KnownApp.Name]?

    public enum Parsed: Equatable, Sendable {
        case run(Command)
        case help, version
        /// Something is wrong with what was typed. The text says what.
        case mistake(String)
    }

    public static func parse(_ arguments: [String]) -> Parsed {
        var command = Command()
        var words: [String] = []
        for argument in arguments {
            switch argument {
            case "--help", "-h", "help": return .help
            case "--version", "-v": return .version
            case "--all", "-a": command.apps = []
            case "--json": command.output = .json
            case "--share": command.output = .share
            case let option where option.hasPrefix("-"): return .mistake("There is no option \(option). Try aidu --help.")
            default: words.append(argument)
            }
        }
        guard !words.isEmpty else { return .run(command) }
        // "aidu lm studio" is one app of two words, "aidu claude cursor" are two apps.
        let whole = KnownApp.matching(words.joined())
        var apps = whole
        if whole.isEmpty {
            for word in words {
                let found = KnownApp.matching(word)
                if found.isEmpty {
                    return .mistake("aidu doesn't know \(word). It knows \(KnownApp.all.map(\.name).joined(separator: ", ")) "
                        + "and Apple Intelligence.\n\nIs one missing? https://github.com/Suman085/aidu/issues/new/choose")
                }
                apps += found.filter { !apps.contains($0) }
            }
        }
        command.apps = apps
        return .run(command)
    }

    public static let help = """
        aidu shows what AI apps take on your Mac's disk. It only looks: it never deletes
        or changes anything, and it never goes online.

          aidu            what each app takes
          aidu claude     one app, part by part: what it is, where it is and what can go
          aidu --all      every app, part by part
          aidu --json     for scripts and agents, with sizes in bytes
          aidu --share    a few lines to post, with nothing but app names and sizes

          aidu --help     this text
          aidu --version  \(version)
        """

    /// What to print for a report.
    public func text(for report: Report, in style: Text) throws -> String {
        var report = report
        if let apps, !apps.isEmpty {
            report = report.only(Set(apps.map(\.id)))
        }
        switch output {
        case .json: return try JSON(report).text()
        case .share: return style.shareable(report, isEverything: apps?.isEmpty ?? true)
        case .text:
            guard let apps else { return style.overview(report) }
            let missing = apps.filter { app in
                !report.apps.contains { $0.id == app.id } && !report.notCounted.contains { $0.id == app.id }
            }
            let nothing = missing.map { "\($0.name) takes nothing worth naming on this Mac." }
            return ([style.details(report)] + nothing).filter { !$0.isEmpty }.joined(separator: "\n")
        }
    }
}

/// The report for other programs.
struct JSON: Encodable {
    let version = AiduCore.version
    let bytes: Int64
    let diskBytes: Int64?
    let freeBytes: Int64?
    let apps: [Report.App]
    let notCounted: [Report.Gap]

    init(_ report: Report) {
        bytes = report.bytes
        diskBytes = report.diskBytes
        freeBytes = report.freeBytes
        apps = report.apps
        notCounted = report.notCounted
    }

    func text() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }
}
