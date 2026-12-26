import Foundation

/// A small local log for finding out why a hold did nothing. Times, finger positions and app
/// identifiers only: never typed text, window titles or anything on screen.
@MainActor
public struct InputLog {
    public let url: URL?
    let limit: Int
    private let stamp: DateFormatter

    public init(url: URL?, limit: Int = 200_000) {
        self.url = url; self.limit = limit
        stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    }

    public static var standard: InputLog {
        InputLog(url: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Swaypad.log"))
    }

    func line(_ text: String) {
        guard let url else { return }
        let data = Data("\(stamp.string(from: Date())) \(text)\n".utf8)
        guard let handle = try? FileHandle(forWritingTo: url) else {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url)
            return
        }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else { return }
        try? handle.write(contentsOf: data)
        if Int(end) + data.count > limit { trim(url) }
    }

    /// Keeps the newer half, from a line start.
    private func trim(_ url: URL) {
        guard let all = try? Data(contentsOf: url) else { return }
        let tail = all.suffix(limit / 2)
        let start = tail.firstIndex(of: 0x0A).map { tail.index(after: $0) } ?? tail.startIndex
        try? Data(tail[start...]).write(to: url, options: .atomic)
    }
}
