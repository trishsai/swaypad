import AppKit

public enum Shell {
    /// One argument for sh or zsh, whatever is in it.
    public static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}

/// How to get to a session. Decided without side effects, so it can be tested.
enum OpenPlan: Equatable {
    case link(URL)
    /// A script for a new Terminal window.
    case terminal(String)
    /// The session is still running somewhere; its app can be brought forward but not its window.
    case stillRunning
    case unavailable(String)

    static func make(_ entry: SessionStore.Entry, hasCodexApp: Bool, tool: String?) -> OpenPlan {
        let s = entry.session
        guard HookIntake.isValidID(s.id) else { return .unavailable("This session has an id Swaypad won’t pass to a command.") }
        switch s.kind {
        case .t3:
            guard let link = entry.link, let url = URL(string: link), url.scheme == "https", url.host == "app.t3.codes" else {
                return .unavailable("T3 Code didn’t give a link for this thread.")
            }
            return .link(url)
        case .codex:
            if hasCodexApp, let url = URL(string: "codex://threads/\(s.id)") { return .link(url) }
            return script(s, [tool ?? "codex", "resume", s.id])
        case .claudeCode:
            // Resuming a session that is still open would run it twice.
            // The list may miss a session, so one a hook last saw busy or waiting counts as open too.
            let busy = !entry.ended && (s.status == .working || s.status == .needsPermission || s.status == .needsInput)
            if entry.alive == true || busy || (entry.alive == nil && !entry.ended) { return .stillRunning }
            return script(s, [tool ?? "claude", "--resume", s.id])
        }
    }

    private static func script(_ s: AgentSession, _ command: [String]) -> OpenPlan {
        var isFolder: ObjCBool = false
        guard HookIntake.isValidDirectory(s.directory), FileManager.default.fileExists(atPath: s.directory, isDirectory: &isFolder), isFolder.boolValue else {
            return .unavailable("This session’s project folder no longer exists.")
        }
        // Interactive login shell, so the tool finds the same PATH it has in your own Terminal. The script deletes itself.
        return .terminal("""
        #!/bin/zsh -il
        rm -f -- "$0"
        cd -- \(Shell.quote(s.directory)) || exit 1
        exec \(command.map(Shell.quote).joined(separator: " "))

        """)
    }
}

@MainActor
enum SessionOpener {
    static var hasCodexApp: Bool { URL(string: "codex://threads/new").flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) } != nil }

    static func openTerminal(_ script: String, in folder: URL) async -> ActionResult {
        let file = folder.appendingPathComponent("open-\(UUID().uuidString).command")
        guard PrivateFile.write(Data(script.utf8), to: file), chmod(file.path, 0o700) == 0,
              let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
            return .failed("Swaypad couldn’t prepare a Terminal window.")
        }
        do {
            _ = try await NSWorkspace.shared.open([file], withApplicationAt: terminal, configuration: .init())
            return .ok("Opened the session in a new Terminal window.")
        } catch { return .failed("Terminal would not open. Start it, then try again.") }
    }

    /// Brings forward the app that hosts a process, by walking up its parents.
    static func activateHost(of pid: pid_t) -> String? {
        var current = pid
        for _ in 0..<12 where current > 1 {
            if let app = NSRunningApplication(processIdentifier: current), app.activationPolicy == .regular {
                app.activate()
                return app.localizedName
            }
            var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
            var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, current]
            guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { break }
            current = info.kp_eproc.e_ppid
        }
        return nil
    }
}
