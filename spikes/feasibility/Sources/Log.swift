import Foundation

/// Line logger: stdout plus an append-only file. Never records typed characters or key codes
/// of ordinary keys.
enum Log {
    static var handle: FileHandle?
    static let lock = NSLock()
    static let stamp: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()

    static func open(_ path: String, append: Bool = false) {
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !append || !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        handle = FileHandle(forWritingAtPath: path)
        _ = try? handle?.seekToEnd()
    }

    static func line(_ s: String) {
        lock.lock(); defer { lock.unlock() }
        let text = "\(stamp.string(from: Date())) \(s)\n"
        FileHandle.standardOutput.write(Data(text.utf8))
        handle?.write(Data(text.utf8))
    }
}

let buildDir = NSHomeDirectory() + "/Library/Caches/Swaypad-build"
