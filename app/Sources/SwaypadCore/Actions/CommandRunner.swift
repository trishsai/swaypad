import Foundation

public struct CommandOutput: Sendable {
    public var status: Int32
    public var out: Data
    public init(status: Int32, out: Data = Data()) { self.status = status; self.out = out }
}

public protocol CommandRunning: Sendable {
    /// nil when the program could not be started. Output goes to `log` instead of memory when given.
    func run(_ executable: URL, _ arguments: [String], directory: URL?, log: URL?, timeout: TimeInterval?) async -> CommandOutput?
}

public struct ProcessRunner: CommandRunning {
    public init() {}

    public func run(_ executable: URL, _ arguments: [String], directory: URL?, log: URL?, timeout: TimeInterval?) async -> CommandOutput? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(returning: Self.runNow(executable, arguments, directory, log, timeout))
            }
        }
    }

    private static func runNow(_ executable: URL, _ arguments: [String], _ directory: URL?, _ log: URL?, _ timeout: TimeInterval?) -> CommandOutput? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.standardInput = FileHandle.nullDevice
        var environment = ProcessInfo.processInfo.environment
        // An app started from Finder has a bare PATH, and command line tools expect more.
        environment["PATH"] = (ToolLocator.searchPaths + [environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        process.environment = environment

        let pipe = Pipe()
        var handle: FileHandle?
        if let log {
            guard PrivateFile.write(Data(), to: log), let file = try? FileHandle(forWritingTo: log) else { return nil }
            handle = file
            process.standardOutput = file
            process.standardError = file
        } else {
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
        }
        defer { try? handle?.close() }
        guard (try? process.run()) != nil else { return nil }
        let kill = DispatchWorkItem { process.terminate() }
        if let timeout { DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: kill) }
        var out = Data()
        if log == nil {
            while let chunk = try? pipe.fileHandleForReading.read(upToCount: 1 << 16), !chunk.isEmpty {
                if out.count < 8 << 20 { out.append(chunk) }
            }
        }
        process.waitUntilExit()
        kill.cancel()
        return CommandOutput(status: process.terminationStatus, out: out)
    }
}

enum ToolLocator {
    static var searchPaths: [String] { [NSHomeDirectory() + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"] }
    static func find(_ name: String) -> URL? {
        searchPaths.map { URL(fileURLWithPath: $0).appendingPathComponent(name) }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}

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
