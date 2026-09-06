import XCTest
@testable import SwaypadCore

final class NormalizerTests: XCTestCase {
    private func record(_ agent: AgentKind, _ json: String, environment: [String: String] = [:]) -> HookRecord? {
        HookIntake.parse(agent: agent, input: Data(json.utf8), truncated: false, now: .now, environment: environment)?.0
    }
    private func check(_ r: HookRecord?, _ agent: AgentKind, _ event: String, _ session: String = "abc", _ directory: String = "/p/a",
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(r?.agent, agent, file: file, line: line)
        XCTAssertEqual(r?.event, event, file: file, line: line)
        XCTAssertEqual(r?.session, session, file: file, line: line)
        XCTAssertEqual(r?.directory, directory, file: file, line: line)
    }

    /// Payloads built from each maker's documented fields. None was captured from a running tool.
    func testEveryAgentsPayloadShape() {
        check(record(.grok, #"{"hookEventName":"SessionStart","sessionId":"abc","cwd":"/p/a","workspaceRoot":"/p"}"#), .grok, "SessionStart")
        check(record(.grok, #"{"hookEventName":"post_tool_use","sessionId":"abc","workspaceRoot":"/p/a","toolName":"Bash"}"#), .grok, "PostToolUse")
        let cursor = #"{"conversation_id":"abc","session_id":"other","hook_event_name":"beforeSubmitPrompt","workspace_roots":["/p/a","/p/b"],"cursor_version":"3.36.4","user_email":"SECRET","transcript_path":"SECRET"}"#
        check(record(.grok, cursor), .grok, "UserPromptSubmit")
        XCTAssertEqual(record(.grok, cursor)?.desktop, true)
        for (status, event) in [("completed", "Stop"), ("error", "StopFailure"), ("aborted", "Interrupt")] {
            check(record(.grok, #"{"conversation_id":"abc","hook_event_name":"stop","status":"\#(status)","workspace_roots":["/p/a"],"cursor_version":"3"}"#), .grok, event)
        }
        let agy = #"{"hookEventName":"PreInvocation","conversationId":"abc","workspacePaths":["/p/a"],"cwd":"","lastUserInput":"SECRET","transcriptPath":"/u/.gemini/antigravity-cli/brain/abc/t.jsonl"}"#
        check(record(.antigravity, agy), .antigravity, "PreInvocation")
        XCTAssertNil(record(.antigravity, agy)?.desktop)
        check(record(.antigravity, #"{"hookEventName":"Stop","conversationId":"abc","cwd":"/p/a","terminationReason":"USER_CANCELED"}"#), .antigravity, "Interrupt")
        XCTAssertEqual(record(.antigravity, #"{"hookEventName":"Stop","conversationId":"abc","cwd":"/p/a","transcriptPath":"/u/.gemini/antigravity/brain/x"}"#)?.desktop, true)
        check(record(.copilot, #"{"hook_event_name":"Stop","session_id":"abc","cwd":"/p/a","stop_reason":"end_turn","transcript_path":"SECRET"}"#), .copilot, "Stop")
        let note = record(.copilot, #"{"hook_event_name":"Notification","session_id":"abc","cwd":"/p/a","message":"SECRET","notification_type":"permission_prompt"}"#)
        XCTAssertEqual(note?.notification, "permission_prompt")
        check(record(.droid, #"{"hook_event_name":"UserPromptSubmit","session_id":"abc","cwd":"/p/a","prompt":"SECRET"}"#), .droid, "UserPromptSubmit")
        check(record(.kiro, #"{"hook_event_name":"agentSpawn","session_id":"abc","cwd":"/p/a"}"#), .kiro, "SessionStart")
        check(record(.kiro, #"{"hook_event_name":"PermissionRequest","session_id":"abc","cwd":"/p/a","tool_name":"execute_bash","tool_input":{"command":"ls"}}"#), .kiro, "PermissionRequest")
        check(record(.openCode, #"{"hook_event_name":"PermissionResolved","session_id":"abc","cwd":"/p/a"}"#), .openCode, "PermissionResolved")
        XCTAssertNil(record(.grok, #"{"hookEventName":"PreToolUse","sessionId":"abc","cwd":"/p/a"}"#), "events that can gate a tool are ignored")
        for agent in AgentKind.allCases where agent != .t3 { XCTAssertEqual(HookIntake.agent(argument: agent.hookArgument!), agent) }
        XCTAssertNil(HookIntake.agent(argument: "t3"))
    }

    func testGrokIsNamedWhateverTheArgumentSays() {
        let claudeShape = #"{"hook_event_name":"Stop","session_id":"abc","cwd":"/p/a"}"#
        check(record(.claudeCode, claudeShape, environment: ["GROK_HOOK_EVENT": "stop"]), .grok, "Stop")
        check(record(.claudeCode, claudeShape), .claudeCode, "Stop")
        check(record(.claudeCode, #"{"hook_event_name":"stop","conversation_id":"abc","cwd":"/p/a","cursor_version":"3"}"#), .grok, "Stop")
    }

    func testATooBigPayloadStillSaysWhichSession() {
        let cut = Data(#"{"conversation_id":"abc","hook_event_name":"stop","cursor_version":"3","workspace_roots":["/p/a"],"prompt":"x"#.utf8)
        check(HookIntake.parse(agent: .claudeCode, input: cut, truncated: true, now: .now)?.0, .grok, "Stop")
        let camel = Data(#"{"hookEventName":"Stop","sessionId":"abc","workspaceRoot":"/p/a","toolInput":{"sessionId":"evil"#.utf8)
        check(HookIntake.parse(agent: .grok, input: camel, truncated: true, now: .now)?.0, .grok, "Stop")
    }

    func testTheSameEventThroughTwoFilesCountsOnce() {
        let now = Date()
        var store = SessionStore()
        func event(_ name: String, _ offset: TimeInterval, desktop: Bool? = nil) -> HookRecord {
            HookRecord(agent: .grok, event: name, session: "abc", directory: "/p/a", date: now + offset, desktop: desktop)
        }
        store.apply(event("Stop", 0))
        store.apply(event("Stop", 0.2, desktop: true))
        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertEqual(store.sessions[0].updatedAt, now)
        XCTAssertEqual(store.entries.values.first?.desktop, true)
        store.apply(event("StopFailure", 0.3))
        XCTAssertEqual(store.sessions[0].status, .failed)
        store.apply(event("StopFailure", 9))
        XCTAssertEqual(store.sessions[0].updatedAt, now + 0.3, "a repeat of the same wait keeps its time anyway")
    }

    func testOldDataDecodesAndAnUnknownAgentIsLeftOut() throws {
        func entry(_ kind: String, _ id: String) -> String {
            #""\#(kind)/\#(id)":{"session":{"id":"\#(id)","kind":"\#(kind)","project":"a","directory":"/p/a","status":"finished","summary":"Turn finished","updatedAt":0,"source":"Claude Code hook"},"ended":false}"#
        }
        let data = Data("{\(entry("claudeCode", "one")),\(entry("skynet", "two")),\"broken\":3}".utf8)
        XCTAssertEqual(SessionStore.decode(data)?.values.map(\.session.id), ["one"])
        let handover = Data(#"{"records":[],"heardFrom":["codex","skynet"]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Handover.self, from: handover).heardFrom, [.codex])
        var line = Data(#"{"agent":"skynet","event":"Stop","session":"a","directory":"/p","date":0}"#.utf8)
        line.append(0x0A)
        line.append(try JSONEncoder().encode(HookRecord(agent: .droid, event: "Stop", session: "b", directory: "/p", date: .now)))
        let inbox = temporaryHome(self).appendingPathComponent("inbox.jsonl")
        try line.write(to: inbox)
        XCTAssertEqual(HookIntake.drain(inbox).map(\.session), ["b"])
    }

    func testOpeningUsesEachToolsOwnResumeCommand() throws {
        let folder = temporaryHome(self).path
        func plan(_ kind: AgentKind, _ status: AgentStatus = .finished, ended: Bool = true, desktop: Bool? = nil) -> OpenPlan {
            let session = AgentSession(id: "abc", kind: kind, project: "a", directory: folder, status: status, summary: "", updatedAt: .now, source: "")
            return OpenPlan.make(.init(session: session, ended: ended, desktop: desktop), hasCodexApp: false, tool: nil)
        }
        for (kind, command) in [(AgentKind.grok, "'grok' '--resume' 'abc'"), (.antigravity, "'agy' '--conversation' 'abc'"), (.copilot, "'copilot' '--resume=abc'"),
                                (.droid, "'droid' '--resume' 'abc'"), (.kiro, "'kiro-cli' 'chat' '--resume-id' 'abc'")] {
            guard case .terminal(let script) = plan(kind) else { return XCTFail("\(kind)") }
            XCTAssertTrue(script.contains("exec \(command)\n"), script)
            XCTAssertEqual(plan(kind, .working, ended: false), .stillRunning, "\(kind)")
        }
        XCTAssertEqual(plan(.droid, ended: false), .stillRunning, "not reported closed")
        if case .stillRunning = plan(.antigravity, ended: false) { XCTFail("Antigravity never says a session closed") }
        XCTAssertEqual(plan(.grok, desktop: true), .app(.grok))
        if case .unavailable = plan(.openCode) {} else { XCTFail() }
    }
}

final class AgentInstallerTests: XCTestCase {
    private func setUpPaths(_ folder: String = "My Apps/it's here") throws -> (EnginePaths, HookInstaller) {
        let home = temporaryHome(self)
        let helper = home.appendingPathComponent("\(folder)/swaypad-hook")
        try FileManager.default.createDirectory(at: helper.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: helper.path, contents: Data("#!/bin/sh\n".utf8), attributes: [.posixPermissions: 0o755])
        let paths = EnginePaths(home: home, helper: helper)
        return (paths, HookInstaller(paths: paths))
    }
    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    private func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }
    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
    private func backups(_ url: URL) -> Int {
        ((try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)) ?? []).filter { $0.contains("swaypad-backup") }.count
    }
    private func json(_ url: URL) throws -> [String: Any] { try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]) }

    /// Another tool's entry in each shared file, which must come back exactly.
    private func shared(_ paths: EnginePaths) -> [(AgentKind, URL, String)] {
        [(.grok, paths.cursorHooks, "{\n  \"version\": 1,\n  \"hooks\": {\n    \"stop\": [\n      {\n        \"command\": \"say done\"\n      }\n    ]\n  }\n}\n"),
         (.antigravity, paths.antigravityHooks, "{\n  \"lint\": {\n    \"Stop\": [\n      {\n        \"command\": \"./lint.sh\"\n      }\n    ]\n  }\n}\n"),
         (.droid, paths.droidHooks, "{\n  \"Stop\": [\n    {\n      \"hooks\": [\n        {\n          \"type\": \"command\",\n          \"command\": \"say done\"\n        }\n      ]\n    }\n  ]\n}\n")]
    }

    func testSharedFilesComeBackExactly() throws {
        let (paths, installer) = try setUpPaths()
        for (kind, url, existing) in shared(paths) {
            try write(existing, to: url)
            XCTAssertFalse(installer.isInstalled(kind), "\(kind)")
            try installer.install(kind)
            XCTAssertTrue(installer.isInstalled(kind), "\(kind)")
            let installed = try read(url)
            XCTAssertTrue(installed.contains("say done") || installed.contains("./lint.sh"))
            XCTAssertEqual(backups(url), 1)
            try installer.install(kind)
            XCTAssertEqual(try read(url), installed, "installing twice changes nothing")
            try installer.remove(kind)
            XCTAssertEqual(try read(url), existing, "\(kind)")
            XCTAssertFalse(installer.isInstalled(kind))
        }
    }

    func testEveryAgentFromNothingAndBack() throws {
        let (paths, installer) = try setUpPaths()
        let files: [AgentKind: [URL]] = [.grok: [paths.grokHooks, paths.cursorHooks], .antigravity: [paths.antigravityHooks], .copilot: [paths.copilotHooks],
                                         .droid: [paths.droidHooks], .kiro: [paths.kiroHooks], .openCode: [paths.openCodePlugin]]
        for (kind, urls) in files {
            try installer.install(kind)
            XCTAssertTrue(installer.isInstalled(kind), "\(kind)")
            for url in urls {
                XCTAssertEqual(permissions(url), 0o600)
                let text = try read(url)
                XCTAssertTrue(text.contains("swaypad-hook"), "\(kind)")
                for gate in ["preToolUse", "PreToolUse", "beforeShellExecution", "beforeMCPExecution", "beforeReadFile", "permissionRequest"] {
                    XCTAssertFalse(text.contains("\"\(gate)\""), "\(kind) \(gate)")
                }
            }
            try installer.remove(kind)
            XCTAssertFalse(installer.isInstalled(kind), "\(kind)")
        }
        XCTAssertFalse(exists(paths.grokHooks), "our own files are removed, not left empty")
        XCTAssertFalse(exists(paths.copilotHooks))
        XCTAssertFalse(exists(paths.kiroHooks))
        XCTAssertFalse(exists(paths.openCodePlugin))
        XCTAssertEqual(try read(paths.droidHooks), "{}\n")
    }

    func testTheFormatsEachToolExpects() throws {
        let (paths, installer) = try setUpPaths()
        let command = Shell.quote(paths.helper.path)
        try installer.install(.grok)
        let cursor = try json(paths.cursorHooks)
        XCTAssertEqual(cursor["version"] as? Int, 1)
        let stop = try XCTUnwrap((cursor["hooks"] as? [String: [[String: Any]]])?["stop"]?.first)
        XCTAssertEqual(stop["command"] as? String, "\(command) grok")
        XCTAssertEqual(Set((cursor["hooks"] as? [String: Any])?.keys.map { $0 } ?? []), ["sessionStart", "beforeSubmitPrompt", "stop", "sessionEnd"])
        XCTAssertNotNil((try json(paths.grokHooks)["hooks"] as? [String: [[String: Any]]])?["Stop"]?.first?["hooks"])
        try installer.install(.antigravity)
        let agy = try XCTUnwrap(try json(paths.antigravityHooks)["swaypad"] as? [String: [[String: Any]]])
        XCTAssertEqual(Set(agy.keys), ["SessionStart", "PreInvocation", "Stop"])
        XCTAssertEqual(agy["Stop"]?.first?["command"] as? String, "\(command) antigravity")
        try installer.install(.copilot)
        let copilot = try XCTUnwrap(try json(paths.copilotHooks)["hooks"] as? [String: [[String: Any]]])
        XCTAssertEqual(copilot["Notification"]?.first?["matcher"] as? String, "permission_prompt|elicitation_dialog")
        XCTAssertEqual(copilot["Stop"]?.first?["timeoutSec"] as? Int, 5)
        XCTAssertEqual(copilot["Stop"]?.first?["type"] as? String, "command")
        try installer.install(.kiro)
        let kiro = try json(paths.kiroHooks)
        XCTAssertEqual(kiro["version"] as? String, "v1")
        let first = try XCTUnwrap((kiro["hooks"] as? [[String: Any]])?.first)
        XCTAssertEqual(first["trigger"] as? String, "SessionStart")
        XCTAssertEqual((first["action"] as? [String: Any])?["command"] as? String, "\(command) kiro")
    }

    func testRefusalsLeaveEveryFileAlone() throws {
        let (paths, installer) = try setUpPaths()
        try write("{ broken", to: paths.cursorHooks)
        XCTAssertThrowsError(try installer.install(.grok))
        XCTAssertEqual(try read(paths.cursorHooks), "{ broken")
        XCTAssertFalse(exists(paths.grokHooks), "neither of Grok's two files is written")

        let settings = paths.droidHooks.deletingLastPathComponent().appendingPathComponent("settings.json")
        try write("{\"hooks\": {\"Stop\": []}}", to: settings)
        XCTAssertThrowsError(try installer.install(.droid), "their Stop hooks would be replaced")
        XCTAssertFalse(exists(paths.droidHooks))
        try write("// comment\n{\"hooks\": {}}", to: settings)
        XCTAssertThrowsError(try installer.install(.droid))
        try write("{\"model\": \"x\"}", to: settings)
        XCTAssertNoThrow(try installer.install(.droid))

        try write("export default {}", to: paths.openCodePlugin)
        XCTAssertThrowsError(try installer.install(.openCode))
        try installer.remove(.openCode)
        XCTAssertEqual(try read(paths.openCodePlugin), "export default {}", "not ours, so not removed")
    }

    func testTheOpenCodePluginSendsOnlyNames() throws {
        let (paths, installer) = try setUpPaths()
        try installer.install(.openCode)
        let plugin = try read(paths.openCodePlugin)
        XCTAssertTrue(plugin.contains("JSON.stringify({ session_id, cwd, hook_event_name })"))
        XCTAssertTrue(plugin.contains("spawn(\"\(paths.helper.path)\", [\"opencode\"]"), plugin)
    }
}
