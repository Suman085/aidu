import Foundation

/// What AI takes on this Mac.
public struct Report: Sendable {
    public enum Kind: String, Encodable, Sendable {
        case app, programs, addOns, models, chats, workFolders, worktrees, virtualMachine
        case browser, backup, cache, temporary, other
        /// Apple Intelligence, which belongs to macOS.
        case system
    }

    /// One line of an app: a folder or a few, what they hold, and what to know before deleting them.
    public struct Part: Encodable, Equatable, Sendable {
        public let kind: Kind
        public let title: String
        public let note: String
        public let bytes: Int64
        public let paths: [String]
    }

    public struct App: Encodable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let bytes: Int64
        /// Biggest first. They add up to the app.
        public let parts: [Part]

        init(id: String, name: String, parts: [Part]) {
            self.id = id
            self.name = name
            self.parts = parts.sorted { $0.bytes > $1.bytes }
            bytes = parts.reduce(0) { $0 + $1.bytes }
        }
    }

    /// Something that is on this Mac and isn't in the total.
    public struct Gap: Encodable, Equatable, Sendable {
        public enum Reason: String, Encodable, Sendable {
            /// macOS shows the app's folder only to programs with Full Disk Access.
            case needsFullDiskAccess
            case onAnotherDisk
            /// macOS didn't say how much it takes.
            case sizeUnknown
        }

        public let id: String
        public let name: String
        public let reason: Reason
        public let path: String?
    }

    /// Biggest first.
    public var apps: [App]
    public var notCounted: [Gap]
    public var diskBytes: Int64?
    public var freeBytes: Int64?

    public init(apps: [App], notCounted: [Gap] = [], diskBytes: Int64? = nil, freeBytes: Int64? = nil) {
        self.apps = apps.sorted { $0.bytes > $1.bytes }
        self.notCounted = notCounted
        self.diskBytes = diskBytes
        self.freeBytes = freeBytes
    }

    public var bytes: Int64 { apps.reduce(0) { $0 + $1.bytes } }

    /// Caches and temporary files, which nobody would miss.
    public var disposableBytes: Int64 {
        apps.flatMap(\.parts).filter { $0.kind == .cache || $0.kind == .temporary }.reduce(0) { $0 + $1.bytes }
    }

    /// Only these apps, by id.
    public func only(_ ids: Set<String>) -> Report {
        var report = self
        report.apps = apps.filter { ids.contains($0.id) }
        report.notCounted = notCounted.filter { ids.contains($0.id) }
        return report
    }
}
