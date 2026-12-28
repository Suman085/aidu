import Darwin
import Foundation
import Synchronization

/// Who is reading, and how wide their window is.
public enum Terminal {
    public static var style: Text {
        let isTerminal = isatty(STDOUT_FILENO) == 1
        let environment = ProcessInfo.processInfo.environment
        var window = winsize()
        let hasWidth = isTerminal && ioctl(STDOUT_FILENO, TIOCGWINSZ, &window) == 0 && window.ws_col > 0
        return Text(hasColor: isTerminal && (environment["NO_COLOR"] ?? "").isEmpty && environment["TERM"] != "dumb",
                    width: hasWidth ? Int(window.ws_col) : 80, hasHints: isTerminal)
    }

    /// Does the work, and shows `notice` to anyone watching if it takes longer than on most Macs.
    public static func whileWaiting<Result>(_ notice: String, _ work: () -> Result) -> Result {
        guard isatty(STDERR_FILENO) == 1, ProcessInfo.processInfo.environment["TERM"] != "dumb" else { return work() }
        let state = NoticeState()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.7) {
            state.isOver.withLock { isOver in
                if !isOver { fputs(notice, stderr) }
            }
        }
        let result = work()
        state.isOver.withLock { isOver in
            isOver = true
            fputs("\r\u{1B}[K", stderr)
        }
        return result
    }

    private final class NoticeState: Sendable {
        let isOver = Mutex(false)
    }
}
