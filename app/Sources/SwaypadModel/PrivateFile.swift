import Foundation

/// Files only this user can read.
public enum PrivateFile {
    public static func makeDirectory(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        chmod(url.path, 0o700)
    }

    @discardableResult
    public static func write(_ data: Data, to url: URL) -> Bool {
        makeDirectory(url.deletingLastPathComponent())
        let temp = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString)")
        // Created private from the first byte, then moved into place in one step.
        guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return false }
        if rename(temp.path, url.path) == 0 { return true }
        unlink(temp.path)
        return false
    }
}
