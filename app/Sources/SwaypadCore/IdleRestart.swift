import Foundation

// Opening the window leaves tens of megabytes behind that AppKit and SwiftUI never give back. Once
// nothing is going on, Swaypad starts a fresh copy of itself and quits: the old copy stops
// listening and leaves before the new one starts, so two never listen to the key.

/// What only a running Swaypad remembers. It goes from one copy to the next through a pipe and is
/// never written to disk.
public struct Handover: Codable, Sendable {
    public var records: [GestureRecord]
    public var selectedSessionID: String?
    public var heardFrom: [AgentKind]
    public var pane: String?
    public var profileID: String?
    public init(records: [GestureRecord] = [], selectedSessionID: String? = nil, heardFrom: [AgentKind] = [],
                pane: String? = nil, profileID: String? = nil) {
        self.records = records; self.selectedSessionID = selectedSessionID; self.heardFrom = heardFrom
        self.pane = pane; self.profileID = profileID
    }

    /// An agent this copy doesn't know is left out, not a reason to lose everything.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        records = try values.decode([GestureRecord].self, forKey: .records)
        selectedSessionID = try values.decodeIfPresent(String.self, forKey: .selectedSessionID)
        heardFrom = (try values.decodeIfPresent([String].self, forKey: .heardFrom) ?? []).compactMap(AgentKind.init)
        pane = try values.decodeIfPresent(String.self, forKey: .pane)
        profileID = try values.decodeIfPresent(String.self, forKey: .profileID)
    }
}

public enum IdleRestart {
    public static let delay: TimeInterval = 60, readyLimit: TimeInterval = 5
    static let greeting = "swaypad-ready "

    /// Seconds still to wait. The window must have been closed, and no hold made, for `delay`.
    public static func wait(closedFor: TimeInterval, sinceHold: TimeInterval, delay: TimeInterval = delay) -> TimeInterval {
        max(0, delay - min(closedFor, sinceHold))
    }

    /// The new copy's side: says it is ready to take over.
    public static func announce(trusted: Bool, to fd: Int32 = STDOUT_FILENO) {
        let line = greeting + (trusted ? "1" : "0") + "\n"
        _ = line.withCString { write(fd, $0, strlen($0)) }
    }

    /// The new copy's side: waits for the old one to hand over and go. nil means the old one kept
    /// itself or died first, so this copy must leave without doing anything.
    public static func inherit(from fd: Int32 = STDIN_FILENO, timeout: TimeInterval = 15, parentGone: () -> Bool = { getppid() == 1 }) -> Handover? {
        let deadline = Date() + timeout
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 1 << 16)
        while true {
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let left = deadline.timeIntervalSinceNow
            guard left > 0, poll(&p, 1, Int32(left * 1000) + 1) > 0 else { return nil }
            let n = read(fd, &chunk, chunk.count)
            if n < 0 { return nil }
            if n == 0 { break }
            data.append(contentsOf: chunk[0..<n])
            guard data.count < 4 << 20 else { return nil }
        }
        guard let handover = try? JSONDecoder().decode(Handover.self, from: data) else { return nil }
        // The pipe closes a moment before the old copy is gone, with its key listener and menu bar item.
        for _ in 0..<300 where !parentGone() { usleep(10_000) }
        return parentGone() ? handover : nil
    }
}

/// The old copy's side of one restart.
public final class Successor: @unchecked Sendable {
    public let pid: pid_t
    private var input: Int32
    private var output: Int32

    /// Starts `executable` in its own session, so it outlives this process and its launchd job.
    public init?(executable: URL, arguments: [String]) {
        var toChild: [Int32] = [-1, -1], fromChild: [Int32] = [-1, -1]
        guard pipe(&toChild) == 0 else { return nil }
        guard pipe(&fromChild) == 0 else { close(toChild[0]); close(toChild[1]); return nil }
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, toChild[0], STDIN_FILENO)
        posix_spawn_file_actions_adddup2(&actions, fromChild[1], STDOUT_FILENO)
        if fcntl(STDERR_FILENO, F_GETFD) >= 0 { posix_spawn_file_actions_addinherit_np(&actions, STDERR_FILENO) }
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT))
        let argv = ([executable.path] + arguments).map { strdup($0) } + [nil]
        let envp = ProcessInfo.processInfo.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var child = pid_t()
        let status = posix_spawn(&child, executable.path, &actions, &attributes, argv, envp)
        close(toChild[0]); close(fromChild[1])
        guard status == 0 else { close(toChild[1]); close(fromChild[0]); return nil }
        pid = child
        input = toChild[1]; output = fromChild[0]
        _ = fcntl(input, F_SETNOSIGPIPE, 1) // a copy that died must not take this one with it
    }

    /// Blocks until the new copy says it is ready: whether it has Accessibility, or nil when it
    /// did not answer in time.
    public func ready(within seconds: TimeInterval = IdleRestart.readyLimit) -> Bool? {
        let deadline = Date() + seconds
        var seen = ""
        var chunk = [UInt8](repeating: 0, count: 256)
        while seen.utf8.count < 4096 {
            var p = pollfd(fd: output, events: Int16(POLLIN), revents: 0)
            let left = deadline.timeIntervalSinceNow
            guard left > 0, poll(&p, 1, Int32(left * 1000) + 1) > 0 else { return nil }
            let n = read(output, &chunk, chunk.count)
            guard n > 0 else { return nil }
            seen += String(decoding: chunk[0..<n], as: UTF8.self)
            if let r = seen.range(of: IdleRestart.greeting), seen[r.upperBound...].contains("\n") {
                return seen[r.upperBound...].hasPrefix("1")
            }
        }
        return nil
    }

    /// Sends what this copy remembers and closes the pipe. The new copy starts once this one has quit.
    public func takeOver(_ handover: Handover) -> Bool {
        guard input >= 0, let data = try? JSONEncoder().encode(handover) else { return false }
        let sent = data.withUnsafeBytes { bytes in
            var done = 0
            while done < bytes.count {
                let n = write(input, bytes.baseAddress! + done, bytes.count - done)
                if n <= 0 { return false }
                done += n
            }
            return true
        }
        // A half sent handover is not decoded, so the new copy leaves and this one stays.
        close(input); input = -1
        return sent
    }

    /// Ends the new copy before it has done anything.
    public func abandon() {
        kill(pid, SIGKILL)
        waitpid(pid, nil, 0)
        if input >= 0 { close(input); input = -1 }
    }

    deinit {
        if input >= 0 { close(input) }
        close(output)
    }
}
