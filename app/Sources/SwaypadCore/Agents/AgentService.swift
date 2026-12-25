import AppKit

/// Feeds the session store from the three reporting sources and acts on a chosen session.
/// It only reads from agents; it never writes to one or answers a permission request.
@MainActor
final class AgentService {
    var onChange: (() -> Void)?
    private(set) var store = SessionStore()
    let installer: HookInstaller
    private let paths: EnginePaths
    private let runner: CommandRunning
    private let claude: URL?
    private let t3: URL?
    private var claudePIDs: [String: pid_t] = [:]
    private var isPolling = false
    private var watcher: DispatchSourceFileSystemObject?
    private var saved = Data()
    /// Whether any hook has ever reported, per agent.
    private(set) var heardFrom: Set<AgentKind> = []

    init(paths: EnginePaths, runner: CommandRunning, claude: URL?, t3: URL?) {
        self.paths = paths; self.runner = runner; self.claude = claude; self.t3 = t3
        installer = HookInstaller(paths: paths)
        if let data = try? Data(contentsOf: paths.sessions), let saved = try? JSONDecoder().decode([String: SessionStore.Entry].self, from: data) {
            store.entries = saved
            heardFrom = Set(saved.values.filter { $0.session.source.hasSuffix("hook") }.map(\.session.kind))
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: paths.temporary.path)) ?? [] {
            try? FileManager.default.removeItem(at: paths.temporary.appendingPathComponent(name))
        }
    }

    var sessions: [AgentSession] { store.sessions }

    /// Picks up hook events as they are written.
    func watch() {
        guard watcher == nil else { return }
        PrivateFile.makeDirectory(paths.support)
        let fd = Darwin.open(paths.inbox.path, O_RDONLY | O_CREAT, 0o600)
        if fd >= 0 { close(fd) }
        let events = Darwin.open(paths.inbox.path, O_EVTONLY)
        guard events >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: events, eventMask: [.write, .extend], queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.readInbox() } }
        source.setCancelHandler { Darwin.close(events) }
        source.resume()
        watcher = source
    }

    func readInbox() {
        let records = HookIntake.drain(paths.inbox)
        guard !records.isEmpty else { return }
        for record in records { store.apply(record); heardFrom.insert(record.agent) }
        changed()
    }

    /// Asks Claude Code and T3 Code what is running. `projects` are folders T3 may know.
    func poll(claudeEnabled: Bool, t3Enabled: Bool, projects: [String]) async {
        guard !isPolling else { return }
        isPolling = true
        defer { isPolling = false }
        readInbox()
        if claudeEnabled { await pollClaude() }
        if t3Enabled, let t3 {
            for directory in projects.filter(HookIntake.isValidDirectory).prefix(12) {
                guard let out = await runner.run(t3, ["thread", "list", "--project", directory, "--json"], directory: nil, log: nil, timeout: 10),
                      out.status == 0, let rows = try? JSONDecoder().decode([T3Row].self, from: out.out) else { continue }
                store.merge(t3: rows, directory: directory, now: Date())
            }
        }
        changed()
    }

    private func pollClaude() async {
        guard let claude else { return }
        let asOf = Date()
        guard let out = await runner.run(claude, ["agents", "--json", "--all"], directory: nil, log: nil, timeout: 10),
              out.status == 0, let rows = try? JSONDecoder().decode([ClaudeRow].self, from: out.out) else { return }
        readInbox() // anything written while the list was being made is newer than it
        claudePIDs = Dictionary(rows.compactMap { r in r.sessionId.flatMap { id in r.pid.map { (id, pid_t($0)) } } }, uniquingKeysWith: { a, _ in a })
        store.merge(claude: rows, asOf: asOf)
        changed()
    }

    /// Attaches waiting requests, deletes those that are resolved, and saves without them.
    private func changed() {
        store.prune(now: Date())
        var waiting = Set<String>()
        for (key, entry) in store.entries {
            let file = HookIntake.pendingFile(paths.pending, entry.session.kind, entry.session.id)
            guard entry.session.status == .needsPermission else { continue }
            waiting.insert(file.lastPathComponent)
            store.entries[key]?.session.permissionDetail = HookIntake.readPending(file)?.detail
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: paths.pending.path)) ?? [] where name.hasSuffix(".json") && !waiting.contains(name) {
            let file = paths.pending.appendingPathComponent(name)
            // A file newer than the last inbox read belongs to an event not seen yet.
            let written = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
            if let written, Date().timeIntervalSince(written) > 5 { try? FileManager.default.removeItem(at: file) }
        }
        var entries = store.entries
        for key in entries.keys { entries[key]?.session.permissionDetail = nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(entries), data != saved, PrivateFile.write(data, to: paths.sessions) { saved = data }
        onChange?()
    }

    func forget(_ kind: AgentKind) {
        store.remove(kind)
        heardFrom.remove(kind)
        changed()
    }

    // MARK: Acting on a session

    func open(_ session: AgentSession) async -> ActionResult {
        // Ask again right before deciding, so a closed session is not taken for an open one.
        if session.kind == .claudeCode { await pollClaude() }
        guard let entry = store.entry(session) else { return .failed("That session is no longer listed.") }
        let tool = ToolLocator.find(session.kind == .codex ? "codex" : "claude")?.path
        switch OpenPlan.make(entry, hasCodexApp: SessionOpener.hasCodexApp, tool: tool) {
        case .link(let url):
            return NSWorkspace.shared.open(url) ? .ok("Opened the session.") : .failed("Nothing on this Mac opens that link.")
        case .terminal(let script):
            return await SessionOpener.openTerminal(script, in: paths.temporary)
        case .stillRunning:
            if let pid = claudePIDs[session.id], let app = SessionOpener.activateHost(of: pid) {
                return .ok("Brought \(app) forward. This session is still running there; Swaypad can’t pick its exact window or tab.")
            }
            return .failed("This session may still be running in another window, and Swaypad can’t focus it. Switch to it yourself.")
        case .unavailable(let reason): return .failed(reason)
        }
    }

    /// The project's uncommitted changes, from git. Agents don't expose their own diff.
    func openDiff(_ session: AgentSession) async -> ActionResult {
        let directory = session.directory
        guard HookIntake.isValidDirectory(directory), FileManager.default.fileExists(atPath: directory) else { return .failed("This session’s project folder no longer exists.") }
        guard let text = await Self.changes(in: directory, runner: runner) else {
            return .failed("That folder isn’t a git project, or git isn’t installed, so there are no changes to show.")
        }
        let name = String(session.project.map { $0.isLetter || $0.isNumber ? $0 : "-" }.prefix(40))
        let file = paths.temporary.appendingPathComponent("\(name)-changes-\(Int(Date().timeIntervalSince1970)).diff")
        guard PrivateFile.write(Data(text.utf8), to: file) else { return .failed("The changes could not be written to a temporary file.") }
        return NSWorkspace.shared.open(file) ? .ok("Opened the project’s uncommitted changes, read from git.") : .failed("No editor opened the changes file.")
    }

    static func changes(in directory: String, runner: CommandRunning) async -> String? {
        let git = URL(fileURLWithPath: "/usr/bin/git")
        // A repository's own config must not make git run other programs.
        let safe = ["-C", directory, "--no-pager", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "diff.external="]
        func run(_ arguments: [String]) async -> String? {
            guard let out = await runner.run(git, safe + arguments, directory: nil, log: nil, timeout: 20), out.status == 0 else { return nil }
            return String(decoding: out.out, as: UTF8.self)
        }
        guard let status = await run(["status", "--short", "--branch"]) else { return nil }
        let flags = ["--no-ext-diff", "--no-textconv", "--no-color"]
        var diff = await run(["diff"] + flags + ["HEAD"])
        if diff == nil { // no commit yet
            let staged = await run(["diff"] + flags + ["--cached"]) ?? ""
            diff = staged + (await run(["diff"] + flags) ?? "")
        }
        return "# Uncommitted changes in \(directory)\n# Read by Swaypad from git, not from the agent. New files are listed below but their contents are not.\n\n\(status)\n\(diff ?? "")"
    }
}
