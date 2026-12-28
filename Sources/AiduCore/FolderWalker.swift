import Darwin

/// One entry of a folder. Only valid during the walker's callback.
struct FolderEntry {
    enum Kind { case file, folder, link, other }

    let kind: Kind
    fileprivate let namePointer: UnsafePointer<CChar>
    /// Its part of the space it occupies on disk. APFS lets copies of a file share one copy of its
    /// contents, and one file can have several names. Each counts for an equal part, so together
    /// they add up to what the disk really holds.
    let bytes: Int64

    var name: String { String(cString: namePointer) }
}

/// Walks a tree a folder at a time with `getattrlistbulk`, which returns every entry of a folder
/// with its size in a few calls, instead of asking about each file. It opens folders, never files.
enum FolderWalker {
    /// Visits `root` and every folder below it, parents before children, depth first. Links aren't
    /// followed, and other disks aren't entered.
    static func walk(_ root: String, visit: (_ folder: String, _ entries: [FolderEntry]) -> Void) {
        var info = stat()
        guard lstat(root, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { return }
        let device = info.st_dev
        let reader = Reader()
        var pending = [root]
        while let path = pending.popLast() {
            reader.read(path, device: device) { entries in
                visit(path, entries)
                for entry in entries.reversed() where entry.kind == .folder { pending.append(path + "/" + entry.name) }
            }
        }
    }

    private final class Reader {
        /// Reused from folder to folder. A folder too big for one buffer takes several, and all of
        /// them stay untouched until it has been visited, because entries point into them.
        private var buffers: [UnsafeMutableRawPointer] = []
        private let bufferSize = 64 * 1024
        private var attributes: attrlist = {
            var list = attrlist()
            list.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
            list.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS) | attrgroup_t(ATTR_CMN_NAME) | attrgroup_t(ATTR_CMN_OBJTYPE)
            list.fileattr = attrgroup_t(ATTR_FILE_LINKCOUNT) | attrgroup_t(ATTR_FILE_ALLOCSIZE)
            // Extended common attributes travel in `forkattr`. ATTR_CMNEXT_CLONE_REFCNT: how many
            // files share all of this one's contents, itself included.
            list.forkattr = 0x0000_1000
            return list
        }()

        deinit {
            buffers.forEach { $0.deallocate() }
        }

        /// Reads a whole folder and hands its entries to `body` while they are valid. A folder that
        /// can't be opened is passed over.
        func read(_ path: String, device: dev_t, body: ([FolderEntry]) -> Void) {
            let folder = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard folder >= 0 else { return }
            defer { close(folder) }
            var info = stat()
            guard fstat(folder, &info) == 0, info.st_dev == device else { return }

            var entries: [FolderEntry] = []
            let options = UInt64(FSOPT_PACK_INVAL_ATTRS) | UInt64(FSOPT_ATTR_CMN_EXTENDED)
            var used = 0
            while true {
                if used == buffers.count {
                    buffers.append(UnsafeMutableRawPointer.allocate(byteCount: bufferSize, alignment: 16))
                }
                let count = getattrlistbulk(folder, &attributes, buffers[used], bufferSize, options)
                guard count > 0 else { break }
                var entry = buffers[used]
                for _ in 0..<count {
                    if let parsed = Self.parse(entry) { entries.append(parsed) }
                    entry += Int(entry.loadUnaligned(as: UInt32.self))
                }
                used += 1
            }
            body(entries)
        }

        /// The layout is fixed because FSOPT_PACK_INVAL_ATTRS packs every attribute asked for:
        /// length, which ones it returned, then the attributes in the order of their bits.
        private static func parse(_ entry: UnsafeMutableRawPointer) -> FolderEntry? {
            var offset = 4 + MemoryLayout<attribute_set_t>.size
            func next<Value: BitwiseCopyable>(_ type: Value.Type) -> Value {
                defer { offset += MemoryLayout<Value>.size }
                return entry.loadUnaligned(fromByteOffset: offset, as: type)
            }
            let nameReference = entry + offset
            let nameOffset = Int(next(Int32.self))
            let nameLength = next(UInt32.self)  // with the NUL at its end
            let type = next(UInt32.self)
            let links = Int64(next(UInt32.self))
            let allocated = next(Int64.self)
            // Zero for empty files, and on disks that can't clone.
            let copies = Int64(next(UInt32.self))
            guard nameLength > 1 else { return nil }

            let kind: FolderEntry.Kind = switch type {
            case UInt32(VREG.rawValue): .file
            case UInt32(VDIR.rawValue): .folder
            case UInt32(VLNK.rawValue): .link
            default: .other
            }
            return FolderEntry(kind: kind,
                               namePointer: UnsafePointer((nameReference + nameOffset).assumingMemoryBound(to: CChar.self)),
                               bytes: kind == .folder ? 0 : allocated / (max(1, links) * max(1, copies)))
        }
    }
}

/// What is at a path itself, without following a link.
enum FileInfo {
    static func kind(_ path: String) -> mode_t? { read(path).map { $0.st_mode & S_IFMT } }

    static func bytes(_ path: String) -> Int64 {
        read(path).map { Int64($0.st_blocks) * 512 / Int64(max(1, $0.st_nlink)) } ?? 0
    }

    static func device(_ path: String) -> dev_t? { read(path)?.st_dev }

    private static func read(_ path: String) -> stat? {
        var info = stat()
        return lstat(path, &info) == 0 ? info : nil
    }

    /// Where a path leads once every link on the way is followed. Nil when nothing is there.
    static func resolved(_ path: String) -> String? {
        guard let real = realpath(path, nil) else { return nil }
        defer { free(real) }
        return String(cString: real)
    }
}
