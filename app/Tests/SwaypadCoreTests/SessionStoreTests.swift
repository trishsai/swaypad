import XCTest
@testable import SwaypadCore

final class SessionStoreTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private func hook(_ event: String, _ id: String = "a", at seconds: Double = 0, tool: String? = nil, notification: String? = nil, agent: AgentKind = .claudeCode) -> HookRecord {
        HookRecord(agent: agent, event: event, session: id, directory: "/p/Atlas", date: t0 + seconds, notification: notification, tool: tool)
    }

    func testOnlyReportedStates() {
        var s = SessionStore()
        let steps: [(HookRecord, AgentStatus)] = [(hook("SessionStart"), .unknown), (hook("UserPromptSubmit"), .working),
            (hook("PermissionRequest", tool: "Bash"), .needsPermission), (hook("PostToolUse", tool: "Read"), .needsPermission),
            (hook("PostToolUse", tool: "Bash"), .working), (hook("Stop"), .finished), (hook("StopFailure"), .failed),
            (hook("Notification", notification: "elicitation_dialog"), .needsInput), (hook("Notification", notification: "auth_success"), .needsInput),
            (hook("SessionEnd"), .finished)]
        for (record, expected) in steps {
            s.apply(record)
            XCTAssertEqual(s.sessions[0].status, expected, record.event)
        }
        XCTAssertEqual(s.sessions[0].project, "Atlas")
        XCTAssertEqual(s.sessions[0].source, "Claude Code hook")
    }

    func testOldestWaitComesFirstAndKeepsItsTime() {
        var s = SessionStore()
        s.apply(hook("PermissionRequest", "first", at: 10, tool: "Bash"))
        s.apply(hook("PermissionRequest", "second", at: 20, tool: "Edit"))
        s.apply(hook("Stop", "done", at: 30))
        s.apply(hook("Notification", "first", at: 40, notification: "permission_prompt"))
        XCTAssertEqual(s.sessions.map(\.id), ["first", "second", "done"])
        XCTAssertEqual(s.sessions[0].updatedAt, t0 + 10)
        XCTAssertEqual(s.sessions[0].summary, "Wants permission to use Bash")
    }

    func testClaudeListCorrectsButNeverOverridesNewerHooks() throws {
        var s = SessionStore()
        s.apply(hook("PermissionRequest", at: 100, tool: "Bash"))
        func row(_ status: String?, waitingFor: String? = nil, pid: Int? = 1) throws -> ClaudeRow {
            var object: [String: Any] = ["sessionId": "a", "cwd": "/p/Atlas", "startedAt": 1_000_000_000]
            object["status"] = status; object["pid"] = pid; object["waitingFor"] = waitingFor
            return try JSONDecoder().decode(ClaudeRow.self, from: JSONSerialization.data(withJSONObject: object))
        }
        s.merge(claude: [try row("busy")], asOf: t0 + 50)
        XCTAssertEqual(s.sessions[0].status, .needsPermission, "the list was taken before the request")
        s.merge(claude: [try row("busy")], asOf: t0 + 150)
        XCTAssertEqual(s.sessions[0].status, .working, "answered in the session")
        s.merge(claude: [try row("waiting", waitingFor: "input needed")], asOf: t0 + 160)
        XCTAssertEqual(s.sessions[0].status, .needsInput)
        s.apply(hook("StopFailure", at: 170))
        s.merge(claude: [try row("idle")], asOf: t0 + 180)
        XCTAssertEqual(s.sessions[0].status, .failed, "idle does not hide a failure")
        s.apply(hook("UserPromptSubmit", at: 190))
        s.merge(claude: [], asOf: t0 + 200)
        XCTAssertEqual(s.sessions[0].status, .unknown)
        XCTAssertEqual(s.entries.values.first?.alive, false)
    }

    func testT3RowsReplaceThatProjectsThreads() throws {
        var s = SessionStore()
        let rows = try JSONDecoder().decode([T3Row].self, from: Data(#"""
        [{"threadId":"t1","status":"running","waitingForInput":false,"updatedAt":"2026-12-25T10:00:00.000Z","link":"https://app.t3.codes/threads/e/t1","title":"SECRET"},
         {"threadId":"t2","status":"waiting","waitingForInput":true,"updatedAt":"2026-12-25T09:00:00.000Z"},
         {"threadId":"t3","status":"something-new","waitingForInput":false,"updatedAt":"bad"}]
        """#.utf8))
        s.merge(t3: rows, directory: "/p/Orchard", now: t0)
        let byID = Dictionary(uniqueKeysWithValues: s.sessions.map { ($0.id, $0) })
        XCTAssertEqual(byID["t1"]?.status, .working)
        XCTAssertEqual(byID["t2"]?.status, .needsInput)
        XCTAssertEqual(byID["t3"]?.status, .unknown)
        XCTAssertNil(byID["t2"]?.permissionDetail)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(s.entries), as: UTF8.self).contains("SECRET"))
        s.merge(t3: [], directory: "/p/Orchard", now: t0)
        XCTAssertEqual(s.sessions, [])
    }

    @MainActor func testPollingAsksOnlyWhatIsEnabled() async {
        let home = temporaryHome(self), runner = FakeRunner()
        let paths = EnginePaths(home: home, helper: home)
        runner.outputs["claude"] = #"[{"sessionId":"a","cwd":"/p/Atlas","pid":5,"status":"busy","name":"SECRET"}]"#
        let service = AgentService(paths: paths, runner: runner, claude: URL(fileURLWithPath: "/x/claude"), t3: URL(fileURLWithPath: "/x/t3"))
        await service.poll(claudeEnabled: false, t3Enabled: false, projects: ["/p/Atlas"])
        XCTAssertEqual(runner.calls, [])
        await service.poll(claudeEnabled: true, t3Enabled: true, projects: ["/p/Atlas"])
        XCTAssertEqual(runner.calls, [["claude", "agents", "--json", "--all"], ["t3", "thread", "list", "--project", "/p/Atlas", "--json"]])
        XCTAssertEqual(service.sessions.map(\.status), [.working])
        XCTAssertFalse(try! String(contentsOf: paths.sessions, encoding: .utf8).contains("SECRET"))
    }

    @MainActor func testRequestIsAttachedThenDeletedOnceResolved() async throws {
        let home = temporaryHome(self), paths = EnginePaths(home: home, helper: home)
        let payload = Data(#"{"session_id":"a","cwd":"/p/Atlas","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"make deploy"}}"#.utf8)
        HookIntake.record(agent: .claudeCode, input: payload, truncated: false, support: paths.support)
        let service = AgentService(paths: paths, runner: FakeRunner(), claude: nil, t3: nil)
        service.readInbox()
        XCTAssertEqual(service.sessions.first?.permissionDetail, "Bash\n\ncommand:\nmake deploy")
        XCTAssertFalse(try String(contentsOf: paths.sessions, encoding: .utf8).contains("make deploy"), "the saved list never holds the request")
    }

    func testDiffAsksGitSafely() async {
        let runner = FakeRunner()
        runner.outputs["git"] = "## main\n M a.swift\n"
        let text = await AgentService.changes(in: "/p/Atlas", runner: runner)
        XCTAssertTrue(text?.contains("Read by Swaypad from git, not from the agent") == true)
        XCTAssertTrue(runner.calls.allSatisfy { $0.contains("core.fsmonitor=false") && !$0.contains("commit") })
        XCTAssertTrue(runner.calls.contains { $0.contains("--no-ext-diff") })
    }
}

final class FakeRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    var outputs: [String: String] = [:]
    var calls: [[String]] = []
    var inputs: [String] = []
    var status: Int32 = 0
    func ask(_ executable: URL, _ arguments: [String], input: Data?, timeout: TimeInterval, complete: @escaping @Sendable (Data) -> Bool) async -> Data? {
        lock.withLock {
            let name = executable.lastPathComponent
            calls.append([name] + arguments)
            let out = Data((outputs[name] ?? "").utf8)
            return complete(out) ? out : nil
        }
    }
    func run(_ executable: URL, _ arguments: [String], directory: URL?, input: Data?, log: URL?, timeout: TimeInterval?) async -> CommandOutput? {
        lock.withLock {
            if let input { inputs.append(String(decoding: input, as: UTF8.self)) }
            let name = executable.lastPathComponent
            calls.append([name] + arguments)
            return CommandOutput(status: status, out: Data((outputs[name] ?? "[]").utf8))
        }
    }
}
