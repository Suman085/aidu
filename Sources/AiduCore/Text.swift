import Foundation

/// The report as people read it in a terminal.
public struct Text: Sendable {
    let home: String
    /// Bold, dim and one colour, which every terminal's theme has its own shades for.
    let hasColor: Bool
    /// In characters.
    let width: Int
    /// Someone is reading, so say what else aidu can do. In a file or another program, it would be in the way.
    let hasHints: Bool
    /// Decides between "12.3" and "12,3".
    let locale: Locale

    public init(home: String = NSHomeDirectory(), hasColor: Bool, width: Int, hasHints: Bool, locale: Locale = .current) {
        self.home = home
        self.locale = locale
        self.hasColor = hasColor
        self.width = min(max(width, 40), 100)
        self.hasHints = hasHints
    }

    // MARK: What each app takes

    public func overview(_ report: Report) -> String {
        guard !report.apps.isEmpty else {
            return (["No AI app takes any space worth naming on this Mac."] + gaps(report)).joined(separator: "\n")
        }
        var title = bold("AI takes \(size(report.bytes)) on this Mac")
        if let disk = report.diskBytes, disk > 0 {
            title += ", \(share(report.bytes, of: disk)) of its disk"
            if let free = report.freeBytes { title += ". \(size(free)) is free" }
        }
        var lines = [title + ".", ""]

        var rows = report.apps.map { (name: $0.name, bytes: $0.bytes) }
        // Those that come to less than a hundredth of it share a line.
        let small = rows.filter { $0.bytes < report.bytes / 100 }
        if small.count > 2 {
            rows = rows.dropLast(small.count) + [("\(small.count) more", small.reduce(0) { $0 + $1.bytes })]
        }
        let names = rows.map(\.name.count).max() ?? 0
        let sizes = rows.map { size($0.bytes).count }.max() ?? 0
        let room = min(width - names - sizes - 6, 40)
        let biggest = max(1, rows.map(\.bytes).max() ?? 1)
        for row in rows {
            var line = "  " + padded(row.name, names) + "  " + bold(padded(size(row.bytes), sizes, left: true))
            if room >= 8 { line += "  " + tinted(bar(Double(row.bytes) / Double(biggest), room)) }
            lines.append(line)
        }

        var notes = gaps(report)
        if report.disposableBytes > 0 {
            notes.insert("\(size(report.disposableBytes)) of it is caches and temporary files.", at: 0)
        }
        if !notes.isEmpty { lines += [""] + notes.flatMap { wrapped($0) } }
        if hasHints {
            let example = report.apps[0].id == AppleIntelligence.id && report.apps.count > 1 ? report.apps[1].id : report.apps[0].id
            let commands = [("aidu \(example)", "what that is, and what can go"), ("aidu --all", "the same for every app"),
                            ("aidu --share", "a few lines to post")]
            let longest = commands.map(\.0.count).max()!
            lines += [""] + commands.map { padded($0.0, longest) + "  " + dim($0.1) }
            lines += ["", dim("From the maker of Mopup, which cleans this up: https://mopup.online/?ref=aidu")]
        }
        return lines.joined(separator: "\n")
    }

    /// What is on this Mac and isn't in the total, and why.
    private func gaps(_ report: Report) -> [String] {
        let hidden = report.notCounted.filter { $0.reason == .needsFullDiskAccess }.map(\.name)
        var notes: [String] = []
        if !hidden.isEmpty {
            notes.append("Not counted: what \(list(hidden)) \(hidden.count == 1 ? "keeps" : "keep"), which macOS shows only to programs "
                + "with Full Disk Access. You can give it to your terminal in System Settings › Privacy & Security.")
        }
        for gap in report.notCounted where gap.reason == .onAnotherDisk {
            notes.append("Not counted: \(tilde(gap.path ?? gap.name)), which is on another disk.")
        }
        for gap in report.notCounted where gap.reason == .sizeUnknown {
            notes.append("Not counted: \(gap.name). It is on this Mac, but macOS didn't say how much it takes. "
                + "System Settings › General › Storage shows it, behind the ⓘ beside macOS.")
        }
        return notes
    }

    // MARK: One app, part by part

    public func details(_ report: Report) -> String {
        let sections = report.apps.map { app -> String in
            var lines = [bold("\(app.name) takes \(size(app.bytes))") + ".", ""]
            let sizes = app.parts.map { size($0.bytes).count }.max() ?? 0
            let indent = String(repeating: " ", count: sizes + 4)
            for part in app.parts {
                lines.append("  " + bold(padded(size(part.bytes), sizes, left: true)) + "  " + tinted(part.title))
                lines += wrapped(part.note, indent: indent)
                lines += part.paths.prefix(4).map { indent + dim(tilde($0)) }
                if part.paths.count > 4 { lines.append(indent + dim("and \(part.paths.count - 4) more")) }
                lines.append("")
            }
            return lines.dropLast().joined(separator: "\n")
        }
        return (sections + [gaps(report).flatMap { wrapped($0) }.joined(separator: "\n")])
            .filter { !$0.isEmpty }.joined(separator: "\n\n\n")
    }

    // MARK: A few lines to post

    /// App names and sizes only: no folders, models or projects, which can say more than people mean to.
    /// `isEverything` is false when they picked the apps, which is not all that AI takes.
    public func shareable(_ report: Report, isEverything: Bool) -> String {
        let apps = report.apps.map { "\($0.name) \(size($0.bytes))" }
        var lines: [String]
        if apps.isEmpty {
            lines = [isEverything ? "No AI app takes any space worth naming on my Mac." : "None of it is on my Mac."]
        } else if !isEverything {
            lines = ["On my Mac:", ""] + apps
        } else {
            let shown = apps.count > 9 ? 8 : apps.count
            lines = ["AI takes \(size(report.bytes)) on my Mac:", ""] + apps.prefix(shown)
            if apps.count > shown {
                lines.append("\(apps.count - shown) more \(size(report.apps.dropFirst(shown).reduce(0) { $0 + $1.bytes }))")
            }
        }
        return (lines + ["", "Measured with aidu: https://github.com/Suman085/aidu"]).joined(separator: "\n")
    }

    // MARK: Pieces

    /// Decimal units, as in Finder and System Settings, no finer than anyone needs: "12.3 GB", "480 MB".
    func size(_ bytes: Int64) -> String {
        let (value, unit, digits) = switch bytes {
        case 999_950_000_000...: (Double(bytes) / 1e12, "TB", 1)
        case 999_500_000...: (Double(bytes) / 1e9, "GB", 1)
        default: (Double(bytes) / 1e6, "MB", 0)
        }
        return value.formatted(.number.precision(.fractionLength(digits)).locale(locale)) + " " + unit
    }

    private func share(_ bytes: Int64, of all: Int64) -> String {
        let share = Double(bytes) / Double(all)
        return share < 0.01 ? "less than 1%" : share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    private func bar(_ share: Double, _ room: Int) -> String {
        let eighths = max(1, Int((share * Double(room * 8)).rounded()))
        return String(repeating: "█", count: eighths / 8) + ["", "▏", "▎", "▍", "▌", "▋", "▊", "▉"][eighths % 8]
    }

    private func padded(_ text: String, _ width: Int, left: Bool = false) -> String {
        let space = String(repeating: " ", count: max(0, width - text.count))
        return left ? space + text : text + space
    }

    func wrapped(_ text: String, indent: String = "") -> [String] {
        var lines: [String] = []
        for word in text.split(separator: " ") {
            if let last = lines.last, last.count + 1 + word.count <= width {
                lines[lines.count - 1] += " " + word
            } else {
                lines.append(indent + word)
            }
        }
        return lines
    }

    private func list(_ names: [String]) -> String {
        names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    private func tilde(_ path: String) -> String {
        path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    private func bold(_ text: String) -> String { styled(text, "1") }
    private func dim(_ text: String) -> String { styled(text, "2") }
    private func tinted(_ text: String) -> String { styled(text, "36") }
    private func styled(_ text: String, _ code: String) -> String { hasColor ? "\u{1B}[\(code)m\(text)\u{1B}[0m" : text }
}
