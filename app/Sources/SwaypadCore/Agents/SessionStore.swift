import Foundation

/// One row of `claude agents --json --all`. Only these fields are read.
struct ClaudeRow: Decodable, Equatable {
    var sessionId: String?
    var cwd: String?
    var pid: Int?
    /// "interactive" or "background".
    var kind: String?
    var status: String?
    var waitingFor: String?
    var state: String?
    var startedAt: Double?
}

/// One row of `t3 thread list --json`. Titles and messages are never read.
struct T3Row: Decodable, Equatable {
    var threadId: String
    var status: String?
    var waitingForInput: Bool?
    var updatedAt: String?
    var link: String?
}

/// What Swaypad knows about agent sessions. Pure: reports go in, a list comes out.
struct SessionStore {
    struct Entry: Codable, Equatable {
        var session: AgentSession
        var pendingTool: String?
        /// The agent said the session closed.
        var ended = false
        /// Whether the agent's own list showed its process. nil when the list was never read.
        var alive: Bool?
        /// The agent's own list called it a background session.
        var background: Bool?
        var link: String?
        /// Reported by a desktop app, so there is no terminal to resume it in.
        var desktop: Bool?
        /// The last hook event applied, so one that arrives through two hook files counts once.
        var last: HookRecord?
    }
    static let claudeList = "Claude Code session list", t3Command = "t3 command"
    static func hookSource(_ kind: AgentKind) -> String { "\(kind.name) \(kind == .openCode ? "plugin" : "hook")" }
    static let keep: TimeInterval = 24 * 3600, limit = 50

    var entries: [String: Entry] = [:]

    /// One entry that can't be read, such as an agent from a newer Swaypad, is left out and the rest kept.
    static func decode(_ data: Data) -> [String: Entry]? {
        struct Lossy: Decodable {
            var entry: Entry?
            init(from decoder: Decoder) throws { entry = try? Entry(from: decoder) }
        }
        return (try? JSONDecoder().decode([String: Lossy].self, from: data))?.compactMapValues(\.entry)
    }

    var sessions: [AgentSession] { AgentSession.ordered(entries.values.map(\.session)) }

    private static func key(_ kind: AgentKind, _ id: String) -> String { "\(kind.rawValue)/\(id)" }
    func entry(_ s: AgentSession) -> Entry? { entries[Self.key(s.kind, s.id)] }

    private static func fresh(_ kind: AgentKind, _ id: String, _ directory: String, _ source: String, _ date: Date) -> Entry {
        Entry(session: AgentSession(id: id, kind: kind, project: (directory as NSString).lastPathComponent, directory: directory,
                                    status: .unknown, summary: "Status not reported", updatedAt: date, source: source))
    }

    /// A wait keeps its original time while it is still the same wait, so "oldest first" stays true.
    private static func set(_ e: inout Entry, _ status: AgentStatus, _ summary: String, _ date: Date) {
        if !(status == e.session.status && status.needsAttention) {
            if status != e.session.status || summary != e.session.summary { e.session.updatedAt = date }
            e.session.summary = summary
        }
        e.session.status = status
        if status != .needsPermission { e.session.permissionDetail = nil; e.pendingTool = nil }
    }

    mutating func apply(_ r: HookRecord) {
        let key = Self.key(r.agent, r.session)
        var e = entries[key] ?? Self.fresh(r.agent, r.session, r.directory, "", r.date)
        if var last = e.last, abs(r.date.timeIntervalSince(last.date)) < 2 {
            last.date = r.date; last.directory = r.directory
            var same = r
            same.desktop = last.desktop // only one of the two files may say so
            if same == last { entries[key]?.desktop = r.desktop ?? e.desktop; return }
        }
        e.last = r
        e.desktop = r.desktop ?? e.desktop
        e.session.source = Self.hookSource(r.agent)
        e.session.directory = r.directory
        e.session.project = (r.directory as NSString).lastPathComponent
        e.ended = r.event == "SessionEnd"
        // An answer to a different tool call leaves the request open.
        let stillWaiting = e.session.status == .needsPermission && e.pendingTool != nil && e.pendingTool != r.tool
        switch r.event {
        case "SessionStart": Self.set(&e, .unknown, "Session started", r.date)
        case "UserPromptSubmit": Self.set(&e, .working, "Working on your last message", r.date)
        case "PermissionRequest":
            let tool = r.tool ?? "a tool"
            e.session.status = .unknown // a new request is a new wait
            Self.set(&e, .needsPermission, "Wants permission to use \(tool)", r.date)
            e.pendingTool = tool
        case "Notification":
            switch r.notification {
            case "permission_prompt": Self.set(&e, .needsPermission, "Needs your permission", r.date)
            case "idle_prompt": Self.set(&e, .finished, "Waiting for your next message", r.date)
            case "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input": Self.set(&e, .needsInput, "Asked you a question", r.date)
            default: break
            }
        case "PostToolUse": if !stillWaiting { Self.set(&e, .working, "Working", r.date) }
        case "PostToolUseFailure": if !stillWaiting { Self.set(&e, .working, "A \(r.tool ?? "tool") call failed, still working", r.date) }
        case "PreInvocation", "PermissionResolved": Self.set(&e, .working, "Working", r.date)
        case "Stop": Self.set(&e, .finished, "Turn finished", r.date)
        case "StopFailure": Self.set(&e, .failed, r.agent == .claudeCode ? "Stopped by an API error" : "The turn ended with an error", r.date)
        case "Interrupt": Self.set(&e, .finished, "Stopped by you", r.date)
        case "SessionEnd":
            e.alive = false
            if e.session.status != .failed { Self.set(&e, .finished, "Session closed", r.date) }
        default: return
        }
        entries[key] = e
    }

    private static func claudeStatus(_ row: ClaudeRow) -> (AgentStatus, String)? {
        switch row.status {
        case "busy": return (.working, "Working")
        case "idle": return (.finished, "Waiting for your next message")
        case "waiting":
            switch row.waitingFor {
            case "permission prompt": return (.needsPermission, "Needs your permission")
            case "sandbox request": return (.needsPermission, "A sandbox request needs your permission")
            case "worker request": return (.needsPermission, "A worker needs your permission")
            default: return (.needsInput, "Waiting for your answer")
            }
        default: break
        }
        switch row.state {
        case "working": return (.working, "Working")
        case "blocked": return (.needsInput, "Blocked, waiting for you")
        case "done": return (.finished, "Finished")
        case "failed": return (.failed, "Failed")
        case "stopped": return (.finished, "Stopped")
        default: return nil
        }
    }

    /// `asOf` is when the list was requested: anything a hook reported after that is newer than it.
    mutating func merge(claude rows: [ClaudeRow], asOf: Date) {
        var listed = Set<String>()
        for row in rows {
            guard let id = row.sessionId, HookIntake.isValidID(id), let directory = row.cwd, HookIntake.isValidDirectory(directory) else { continue }
            let key = Self.key(.claudeCode, id)
            listed.insert(key)
            let known = entries[key]
            var e = known ?? Self.fresh(.claudeCode, id, directory, Self.claudeList, asOf)
            e.alive = row.pid != nil
            if let kind = row.kind { e.background = kind == "background" }
            if e.alive == true { e.ended = false }
            if let (status, summary) = Self.claudeStatus(row), known == nil || e.session.updatedAt <= asOf {
                // A finished turn that failed still reads as idle in the list.
                let hidesFailure = status == .finished && e.session.status == .failed
                if !hidesFailure && status != e.session.status {
                    let done = status == .finished || status == .failed
                    Self.set(&e, status, summary, known == nil && done ? row.startedAt.map { Date(timeIntervalSince1970: $0 / 1000) } ?? asOf : asOf)
                    e.session.source = Self.claudeList
                }
            }
            entries[key] = e
        }
        for (key, var e) in entries where e.session.kind == .claudeCode && !listed.contains(key) && e.session.updatedAt <= asOf {
            let wasAlive = e.alive == true
            e.alive = false
            if wasAlive && (e.session.status == .working || e.session.status == .needsPermission || e.session.status == .needsInput) {
                Self.set(&e, .unknown, "No longer running", asOf)
            }
            entries[key] = e
        }
    }

    mutating func merge(t3 rows: [T3Row], directory: String, now: Date) {
        let precise = ISO8601DateFormatter(), plain = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func date(_ s: String?) -> Date { s.flatMap { precise.date(from: $0) ?? plain.date(from: $0) } ?? now }
        let newest = rows.filter { HookIntake.isValidID($0.threadId) }.sorted { date($0.updatedAt) > date($1.updatedAt) }
        let shown = newest.enumerated().filter { $0.offset < 8 || $0.element.waitingForInput == true }.map(\.element)
        entries = entries.filter { $0.value.session.kind != .t3 || $0.value.session.directory != directory || shown.map(\.threadId).contains($0.value.session.id) }
        for row in shown {
            let (status, summary): (AgentStatus, String) = if row.waitingForInput == true { (.needsInput, "Waiting for your answer or approval") }
            else {
                switch row.status {
                case "preparing", "queued", "starting", "running": (.working, "Working")
                case "waiting": (.working, "Waiting on something other than you")
                case "completed": (.finished, "Finished")
                case "idle": (.finished, "Idle")
                case "failed": (.failed, "The last run failed")
                case "interrupted", "cancelled", "rolled_back": (.finished, "Stopped")
                default: (.unknown, "Status not reported")
                }
            }
            var e = Self.fresh(.t3, row.threadId, directory, Self.t3Command, now)
            e.session.status = status; e.session.summary = summary; e.session.updatedAt = date(row.updatedAt)
            e.link = row.link
            entries[Self.key(.t3, row.threadId)] = e
        }
    }

    mutating func remove(_ kind: AgentKind) { entries = entries.filter { $0.value.session.kind != kind } }

    mutating func prune(now: Date) {
        entries = entries.filter { $0.value.session.status.needsAttention || $0.value.alive == true || now.timeIntervalSince($0.value.session.updatedAt) < Self.keep }
        if entries.count > Self.limit {
            let kept = Set(sessions.prefix(Self.limit).map { Self.key($0.kind, $0.id) })
            entries = entries.filter { kept.contains($0.key) }
        }
    }
}
