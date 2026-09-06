import AppKit

/// Feeds the session store from the three reporting sources and acts on a chosen session.
/// It only reads from agents; it never writes to one or answers a permission request.
@MainActor
final class AgentService {
    var onChange: (() -> Void)?
    /// Something was written to the inbox, or it is time to look anyway.
    var onInbox: (() -> Void)?
    private(set) var store = SessionStore()
    let installer: HookInstaller
    private let paths: EnginePaths
    private let runner: CommandRunning
    private let claude: URL?
    private let t3: URL?
    private let locate: (String) -> URL?
    private var claudePIDs: [String: pid_t] = [:]
    private(set) var isPolling = false
    private var watcher: DispatchSourceFileSystemObject?
    private var saved = Data()
    /// When each session was last reported on. A wait or a long turn can keep its `updatedAt`.
    private var reported: [String: Date] = [:]
    /// Whether any hook has ever reported, per agent.
    var heardFrom: Set<AgentKind> = []

    /// Opens a script in a new Terminal window. Tests replace it.
    var openTerminal: (String) async -> ActionResult
    /// Finds and brings forward the terminal tab a process is in. Tests replace it.
    var focus: (pid_t) async -> ActionResult
    /// Opens a changed file in an editor. Tests replace it.
    var openFile: (URL, Bool) async -> ActionResult = { await ChangeList.open($0, isBinary: $1) }

    init(paths: EnginePaths, runner: CommandRunning, claude: URL?, t3: URL?, locate: @escaping (String) -> URL? = ToolLocator.find) {
        self.paths = paths; self.runner = runner; self.claude = claude; self.t3 = t3; self.locate = locate
        openTerminal = { await SessionOpener.openTerminal($0, in: paths.temporary) }
        focus = { await TerminalFocus(runner: runner, tmux: locate("tmux")).focus($0) }
        installer = HookInstaller(paths: paths)
        if let data = try? Data(contentsOf: paths.sessions), let saved = SessionStore.decode(data) {
            store.entries = saved
            heardFrom = Set(saved.values.filter { $0.session.source == SessionStore.hookSource($0.session.kind) }.map(\.session.kind))
            attachRequests() // they are never saved with the sessions
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: paths.temporary.path)) ?? [] {
            try? FileManager.default.removeItem(at: paths.temporary.appendingPathComponent(name))
        }
    }

    var sessions: [AgentSession] { store.sessions }

    /// The newest report about a session that is working now. nil when none is.
    var lastReportOfWork: Date? {
        store.entries.filter { $0.value.session.status == .working && !$0.value.ended }
            .map { key, entry in reported[key] ?? max(entry.session.updatedAt, entry.last?.date ?? .distantPast) }.max()
    }

    private func attachRequests() {
        for (key, entry) in store.entries where entry.session.status == .needsPermission {
            store.entries[key]?.session.permissionDetail = HookIntake.readPending(HookIntake.pendingFile(paths.pending, entry.session.kind, entry.session.id))?.detail
        }
    }

    func stopWatching() { watcher?.cancel(); watcher = nil }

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
        onInbox?()
        let records = HookIntake.drain(paths.inbox)
        guard !records.isEmpty else { return }
        for record in records {
            store.apply(record); heardFrom.insert(record.agent)
            reported["\(record.agent.rawValue)/\(record.session)"] = record.date
        }
        changed()
    }

    /// Asks Claude Code and T3 Code what is running. `projects` are folders T3 may know.
    func poll(claudeEnabled: Bool, t3Enabled: Bool, projects: [String]) async {
        guard !isPolling else { return }
        isPolling = true
        defer { isPolling = false }
        readInbox()
        if claudeEnabled { await pollClaude() }
        if t3Enabled {
            for directory in projects.filter(HookIntake.isValidDirectory).prefix(12) { await pollT3(directory) }
        }
        changed()
    }

    private func pollT3(_ directory: String) async {
        guard let t3, let out = await runner.run(t3, ["thread", "list", "--project", directory, "--json"], directory: nil, log: nil, timeout: 10),
              out.status == 0, let rows = try? JSONDecoder().decode([T3Row].self, from: out.out) else { return }
        store.merge(t3: rows, directory: directory, now: Date())
        for row in rows where ["preparing", "queued", "starting", "running"].contains(row.status) { reported["t3/\(row.threadId)"] = Date() }
    }

    private func pollClaude() async {
        guard let claude else { return }
        let asOf = Date()
        guard let out = await runner.run(claude, ["agents", "--json", "--all"], directory: nil, log: nil, timeout: 10),
              out.status == 0, let rows = try? JSONDecoder().decode([ClaudeRow].self, from: out.out) else { return }
        readInbox() // anything written while the list was being made is newer than it
        claudePIDs = Dictionary(rows.compactMap { r in r.sessionId.flatMap { id in r.pid.map { (id, pid_t($0)) } } }, uniquingKeysWith: { a, _ in a })
        store.merge(claude: rows, asOf: asOf)
        for row in rows where row.status == "busy" || row.state == "working" {
            if let id = row.sessionId { reported["claudeCode/\(id)"] = asOf }
        }
        changed()
    }

    /// Attaches waiting requests, deletes those that are resolved, and saves without them.
    private func changed() {
        store.prune(now: Date())
        attachRequests()
        let waiting = Set(store.entries.values.filter { $0.session.status == .needsPermission }
            .map { HookIntake.pendingFile(paths.pending, $0.session.kind, $0.session.id).lastPathComponent })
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

    // MARK: Sending a message
    // Only ever from a click made while the whole message and its target were on screen.

    /// The tool a plan needs, or nil when it isn't on this Mac.
    private func url(_ program: String) -> URL? {
        switch program {
        case "claude": claude ?? locate(program)
        case "t3": t3 ?? locate(program)
        default: locate(program)
        }
    }

    /// Why `plan` can't be carried out, or nil.
    func problem(with plan: SendPlan) -> String? {
        switch plan {
        case .blocked(let reason): reason
        case .run(let program, _, _, _), .terminal(let program, _, _, _, _):
            url(program) == nil ? "The \(program) command wasn’t found on this Mac." : nil
        }
    }

    /// Asks again what the session is doing, so nothing is sent into a question that just appeared.
    func send(_ message: String, to session: AgentSession) async -> ActionResult {
        switch session.kind {
        case .claudeCode: await pollClaude()
        case .t3: await pollT3(session.directory)
        default: break
        }
        readInbox()
        changed()
        guard let entry = store.entry(session) else { return .failed("That session is no longer listed.") }
        return await carryOut(SendPlan.send(message, to: entry))
    }

    func carryOut(_ plan: SendPlan) async -> ActionResult {
        if let reason = problem(with: plan) { return .failed(reason) }
        switch plan {
        case .blocked(let reason): return .failed(reason)
        case .run(let program, let arguments, let input, let done):
            guard let tool = url(program) else { return .failed("The \(program) command wasn’t found on this Mac.") }
            // What the program prints is not kept: it can repeat the message.
            let out = await runner.run(tool, arguments, directory: nil, input: input.map { Data($0.utf8) }, log: nil, timeout: 30)
            guard out?.status == 0 else {
                return .failed("\(program) reported an error, so the message may not have arrived. Look at the session before sending it again.")
            }
            return .ok(done)
        case .terminal(let program, let arguments, let directory, let message, let done):
            var file: URL?
            if let message {
                let written = paths.temporary.appendingPathComponent("message-\(UUID().uuidString).txt")
                guard PrivateFile.write(Data(message.utf8), to: written) else { return .failed("Swaypad couldn’t prepare the message.") }
                file = written
            }
            let script = SendPlan.script(program: url(program)?.path ?? program, arguments: arguments, directory: directory, messageFile: file?.path)
            let result = await openTerminal(script)
            if !result.succeeded, let file { try? FileManager.default.removeItem(at: file) }
            return result.succeeded ? .ok(done) : result
        }
    }

    // MARK: Usage limits

    /// What Codex and Antigravity say is left. A tool that isn't here or doesn't answer adds nothing.
    func readLimits() async -> [AgentLimit] {
        let now = Date()
        var found: [AgentLimit] = []
        if let codex = url("codex"), let out = await runner.ask(codex, ["app-server"], input: Limits.codexRequest, timeout: Limits.timeout, complete: Limits.codexAnswered) {
            found += Limits.codex(out, now: now)
        }
        if let agy = url("agy"), let out = await runner.ask(agy, ["usage", "--json"], input: nil, timeout: Limits.timeout, complete: Limits.agyAnswered) {
            found += Limits.agy(out, now: now)
        }
        return found
    }

    // MARK: Changed files

    func changedFiles(in directory: String) async -> ChangeList { await ChangeList.read(directory, runner: runner) }

    // MARK: Acting on a session

    func open(_ session: AgentSession) async -> ActionResult {
        // Ask again right before deciding, so a closed session is not taken for an open one.
        if session.kind == .claudeCode { await pollClaude() }
        guard let entry = store.entry(session) else { return .failed("That session is no longer listed.") }
        let tool = ToolLocator.find(AgentDetector.program(session.kind))?.path
        switch OpenPlan.make(entry, hasCodexApp: SessionOpener.hasCodexApp, tool: tool) {
        case .link(let url):
            return NSWorkspace.shared.open(url) ? .ok("Opened the session.") : .failed("Nothing on this Mac opens that link.")
        case .terminal(let script):
            return await SessionOpener.openTerminal(script, in: paths.temporary)
        case .stillRunning:
            if let pid = claudePIDs[session.id] { return await focus(pid) }
            return .failed("This session may still be running in another window, and Swaypad can’t focus it. Switch to it yourself.")
        case .app(let kind):
            guard let app = AgentDetector.app(kind), (try? await NSWorkspace.shared.openApplication(at: app, configuration: .init())) != nil else {
                return .failed("The \(kind.name) app couldn’t be opened. Switch to it yourself.")
            }
            return .ok("Opened \(app.deletingPathExtension().lastPathComponent). It has no way to open one chat from outside, so pick it there.")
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
        let git = Git(directory: directory, runner: runner)
        func run(_ arguments: [String]) async -> String? { await git.run(arguments) }
        guard let status = await run(["status", "--short", "--branch"]) else { return nil }
        let flags = Git.diffFlags
        var diff = await run(["diff"] + flags + ["HEAD"])
        if diff == nil { // no commit yet
            let staged = await run(["diff"] + flags + ["--cached"]) ?? ""
            diff = staged + (await run(["diff"] + flags) ?? "")
        }
        return "# Uncommitted changes in \(directory)\n# Read by Swaypad from git, not from the agent. New files are listed below but their contents are not.\n\n\(status)\n\(diff ?? "")"
    }
}
