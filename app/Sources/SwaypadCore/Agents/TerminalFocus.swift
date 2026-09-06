import AppKit

/// Brings forward the exact tmux pane and Terminal or iTerm2 tab that holds a process, found by
/// its tty. Asks nothing of an app unless that app is the one showing the process.
@MainActor
struct TerminalFocus {
    struct Host {
        var pid: pid_t
        var bundleID: String?
        var name: String
    }
    nonisolated static let terminal = "com.apple.Terminal", iterm = "com.googlecode.iterm2"

    var runner: CommandRunning
    var tmux: URL?
    // What the Mac says about a process. Tests replace these.
    var tty: (pid_t) -> String? = { TerminalFocus.tty(of: $0) }
    var host: (pid_t) -> Host? = { TerminalFocus.host(of: $0) }
    var activate: (Host) -> Void = { NSRunningApplication(processIdentifier: $0.pid)?.activate() }

    func focus(_ pid: pid_t) async -> ActionResult {
        var pid = pid, device = tty(pid), inTmux = false
        if let held = device, let pane = await pane(on: held) {
            _ = await command(tmux, ["select-window", "-t", pane.window])
            _ = await command(tmux, ["select-pane", "-t", pane.pane])
            // tmux shows it in whichever window is attached, which is somewhere else entirely.
            guard let client = await client(of: pane.session) else {
                return .failed("That session is in a tmux session no window is showing. Attach to it, then try again.")
            }
            if client.session != pane.session { _ = await command(tmux, ["switch-client", "-c", "/dev/" + client.tty, "-t", pane.session]) }
            (pid, device, inTmux) = (client.pid, client.tty, true)
        }
        let paneNote = inTmux ? "Selected its tmux pane. " : ""
        guard let host = host(pid) else {
            return .failed("\(paneNote)Swaypad couldn’t find the window showing this session. Switch to it yourself.")
        }
        guard let device, let script = Self.script(for: host.bundleID) else {
            activate(host)
            return .ok("\(paneNote)Brought \(host.name) forward. Swaypad can’t pick a window or tab in it.")
        }
        // In a process of its own, so AppleScript is never loaded into Swaypad.
        let answer = await command(URL(fileURLWithPath: "/usr/bin/osascript"), ["-e", script, "/dev/" + device], timeout: 60)
        if answer == "found" { return .ok("\(paneNote)Brought its \(host.name) tab forward.") }
        activate(host)
        if answer == "error -1743" {
            return .failed("\(paneNote)Brought \(host.name) forward, but macOS didn’t let Swaypad choose the tab. Allow it in System Settings › Privacy & Security › Automation.")
        }
        return .ok("\(paneNote)Brought \(host.name) forward, but its tab couldn’t be picked out.")
    }

    // MARK: tmux

    private func command(_ program: URL?, _ arguments: [String], timeout: TimeInterval = 5) async -> String? {
        guard let program, let out = await runner.run(program, arguments, directory: nil, log: nil, timeout: timeout), out.status == 0 else { return nil }
        return String(decoding: out.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The pane whose terminal this is. Only ids and device names are asked for.
    private func pane(on device: String) async -> (session: String, window: String, pane: String)? {
        let list = await command(tmux, ["list-panes", "-a", "-F", "#{pane_tty}\t#{session_id}\t#{window_id}\t#{pane_id}"])
        for line in list?.split(separator: "\n") ?? [] {
            let parts = line.split(separator: "\t").map(String.init)
            if parts.count == 4, parts[0] == "/dev/" + device { return (parts[1], parts[2], parts[3]) }
        }
        return nil
    }

    /// A window attached to tmux, one already showing that session if there is one.
    private func client(of session: String) async -> (tty: String, session: String, pid: pid_t)? {
        let list = await command(tmux, ["list-clients", "-F", "#{client_tty}\t#{session_id}\t#{client_pid}"])
        let clients = (list?.split(separator: "\n") ?? []).compactMap { line -> (tty: String, session: String, pid: pid_t)? in
            let parts = line.split(separator: "\t").map(String.init)
            guard parts.count == 3, parts[0].hasPrefix("/dev/"), let pid = pid_t(parts[2]) else { return nil }
            return (String(parts[0].dropFirst(5)), parts[1], pid)
        }
        return clients.first { $0.session == session } ?? clients.first
    }

    // MARK: The terminal apps

    /// Selects the tab on the device given as the first argument, and answers "found".
    static func script(for bundleID: String?) -> String? {
        let body: String
        switch bundleID {
        case terminal: body = """
                    repeat with w in windows
                        repeat with t in tabs of w
                            if tty of t is target then
                                set selected of t to true
                                set index of w to 1
                                activate
                                return "found"
                            end if
                        end repeat
                    end repeat
            """
        case iterm: body = """
                    repeat with w in windows
                        repeat with t in tabs of w
                            repeat with s in sessions of t
                                if tty of s is target then
                                    select w
                                    select t
                                    select s
                                    activate
                                    return "found"
                                end if
                            end repeat
                        end repeat
                    end repeat
            """
        default: return nil
        }
        return """
        on run argv
            set target to item 1 of argv
            try
                tell application id "\(bundleID ?? "")"
        \(body)
                end tell
            on error number n
                return "error " & n
            end try
            return "missing"
        end run
        """
    }

    // MARK: Processes

    private static func info(_ pid: pid_t) -> kinfo_proc? {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        return sysctl(&mib, 4, &info, &size, nil, 0) == 0 && size > 0 ? info : nil
    }

    /// "ttys003", or nil for a process with no terminal.
    static func tty(of pid: pid_t) -> String? {
        guard let device = info(pid)?.kp_eproc.e_tdev, device != -1, let name = devname(device, S_IFCHR) else { return nil }
        let text = String(cString: name)
        return text.hasPrefix("tty") ? text : nil
    }

    /// The app that hosts a process, found by walking up its parents.
    static func host(of pid: pid_t) -> Host? {
        func app(_ running: NSRunningApplication) -> Host {
            Host(pid: running.processIdentifier, bundleID: running.bundleIdentifier, name: running.localizedName ?? "its app")
        }
        var current = pid
        for _ in 0..<12 where current > 1 {
            if let running = NSRunningApplication(processIdentifier: current), running.activationPolicy == .regular { return app(running) }
            guard var found = info(current) else { break }
            let name = withUnsafeBytes(of: &found.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            // iTerm2 keeps sessions in a server of its own, which the app is not the parent of.
            if name.hasPrefix("iTermServer") { return NSRunningApplication.runningApplications(withBundleIdentifier: iterm).first.map(app) }
            current = found.kp_eproc.e_ppid
        }
        return nil
    }
}
