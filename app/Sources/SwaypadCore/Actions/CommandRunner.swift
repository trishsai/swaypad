import Foundation
import os

public struct CommandOutput: Sendable {
    public var status: Int32
    public var out: Data
    public init(status: Int32, out: Data = Data()) { self.status = status; self.out = out }
}

public protocol CommandRunning: Sendable {
    /// nil when the program could not be started. `input` goes on stdin, and output goes to `log`
    /// instead of memory when given.
    func run(_ executable: URL, _ arguments: [String], directory: URL?, input: Data?, log: URL?, timeout: TimeInterval?) async -> CommandOutput?
    /// Reads until `complete` says the answer is all there, then ends the program. stdin stays open
    /// while there is `input`. Returns nil, and ends the program, after `timeout`.
    func ask(_ executable: URL, _ arguments: [String], input: Data?, timeout: TimeInterval, complete: @escaping @Sendable (Data) -> Bool) async -> Data?
}

extension CommandRunning {
    public func run(_ executable: URL, _ arguments: [String], directory: URL?, log: URL?, timeout: TimeInterval?) async -> CommandOutput? {
        await run(executable, arguments, directory: directory, input: nil, log: log, timeout: timeout)
    }
}

public struct ProcessRunner: CommandRunning {
    public init() {}

    /// Programs running now. Swaypad does not restart itself while one is.
    public static var live: Int { count.withLock { $0 } }
    private static let count = OSAllocatedUnfairLock(initialState: 0)

    public func run(_ executable: URL, _ arguments: [String], directory: URL?, input: Data?, log: URL?, timeout: TimeInterval?) async -> CommandOutput? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(returning: Self.runNow(executable, arguments, directory, input, log, timeout))
            }
        }
    }

    public func ask(_ executable: URL, _ arguments: [String], input: Data?, timeout: TimeInterval, complete: @escaping @Sendable (Data) -> Bool) async -> Data? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .utility).async {
                done.resume(returning: Self.askNow(executable, arguments, input, timeout, complete))
            }
        }
    }

    private static func askNow(_ executable: URL, _ arguments: [String], _ input: Data?, _ timeout: TimeInterval, _ complete: (Data) -> Bool) -> Data? {
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        count.withLock { $0 += 1 }
        defer { count.withLock { $0 -= 1 } }
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        if let input { try? stdin.fileHandleForWriting.write(contentsOf: input) }
        else { try? stdin.fileHandleForWriting.close() }

        let fd = stdout.fileHandleForReading.fileDescriptor, deadline = Date() + timeout
        var out = Data(), answer: Data?
        var chunk = [UInt8](repeating: 0, count: 1 << 16)
        // Waited on with poll, so nothing it started can hold this thread past the deadline.
        while answer == nil, out.count < 1 << 20 {
            let left = deadline.timeIntervalSinceNow
            var wait = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard left > 0, poll(&wait, 1, Int32(left * 1000)) > 0 else { break }
            let n = read(fd, &chunk, chunk.count)
            if n <= 0 { break }
            out.append(contentsOf: chunk[0..<n])
            if complete(out) { answer = out }
        }
        try? stdin.fileHandleForWriting.close()
        process.terminate()
        let pid = process.processIdentifier
        let insist = DispatchWorkItem { kill(pid, SIGKILL) }
        DispatchQueue.global().asyncAfter(deadline: .now() + 1, execute: insist)
        process.waitUntilExit()
        insist.cancel()
        return answer
    }

    private static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        // An app started from Finder has a bare PATH, and command line tools expect more.
        environment["PATH"] = (ToolLocator.searchPaths + [environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        return environment
    }

    private static func runNow(_ executable: URL, _ arguments: [String], _ directory: URL?, _ input: Data?, _ log: URL?, _ timeout: TimeInterval?) -> CommandOutput? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let stdin = input == nil ? nil : Pipe()
        process.standardInput = stdin ?? FileHandle.nullDevice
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
        count.withLock { $0 += 1 }
        defer { count.withLock { $0 -= 1 } }
        let kill = DispatchWorkItem { process.terminate() }
        if let timeout { DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: kill) }
        if let stdin, let input {
            // A program that exits early must give an error here, not end Swaypad.
            _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? stdin.fileHandleForWriting.write(contentsOf: input)
            try? stdin.fileHandleForWriting.close()
        }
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
    /// Where some agents' own installers put them. Looked in, but not added to any program's PATH.
    private static var toolPaths: [String] { searchPaths + [".claude/local", ".grok/bin", ".opencode/bin", ".factory/bin", ".kiro/bin"].map { NSHomeDirectory() + "/" + $0 } }
    static func find(_ name: String) -> URL? {
        toolPaths.map { URL(fileURLWithPath: $0).appendingPathComponent(name) }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
