import XCTest
@testable import SwaypadCore

final class HookTests: XCTestCase {
    private func payload(_ event: String, _ extra: [String: Any] = [:]) -> Data {
        var p: [String: Any] = ["session_id": "abc-123", "cwd": "/tmp/project", "hook_event_name": event,
                                "transcript_path": "/secret/TRANSCRIPT.jsonl", "prompt": "SECRET-PROMPT",
                                "last_assistant_message": "SECRET-REPLY", "session_title": "SECRET-TITLE",
                                "error": "SECRET-ERROR", "background_tasks": [["command": "SECRET-TASK"]]]
        extra.forEach { p[$0] = $1 }
        return try! JSONSerialization.data(withJSONObject: p)
    }
    private func everything(under folder: URL) -> String {
        (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? [])
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined()
    }

    func testSecretsAndPromptsAreDropped() {
        let support = temporaryHome(self).appendingPathComponent("s")
        for event in HookIntake.events where event != "PermissionRequest" {
            HookIntake.record(agent: .claudeCode, input: payload(event, ["tool_name": "Bash", "tool_input": ["command": "SECRET-INPUT"]]), truncated: false, support: support)
        }
        let kept = everything(under: support)
        XCTAssertTrue(kept.contains("abc-123"))
        XCTAssertFalse(kept.contains("SECRET"), kept)
        XCTAssertEqual(permissions(support), 0o700)
        XCTAssertEqual(permissions(support.appendingPathComponent("inbox.jsonl")), 0o600)
        let records = HookIntake.drain(support.appendingPathComponent("inbox.jsonl"))
        XCTAssertEqual(records.count, HookIntake.events.count - 1)
        XCTAssertEqual(HookIntake.drain(support.appendingPathComponent("inbox.jsonl")), [])
    }

    func testPermissionRequestLivesInItsOwnFileUntilResolved() throws {
        let support = temporaryHome(self).appendingPathComponent("s")
        let file = support.appendingPathComponent("pending/claudeCode-abc-123.json")
        let ask = payload("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "rm -rf build", "description": "Clean"]])
        HookIntake.record(agent: .claudeCode, input: ask, truncated: false, support: support)
        let pending = try XCTUnwrap(HookIntake.readPending(file))
        XCTAssertEqual(pending.detail, "Bash\n\ncommand:\nrm -rf build\n\ndescription:\nClean")
        XCTAssertEqual(permissions(file), 0o600)
        XCTAssertFalse(try String(contentsOf: support.appendingPathComponent("inbox.jsonl"), encoding: .utf8).contains("rm -rf"), "the request is only in its own file")

        HookIntake.record(agent: .claudeCode, input: payload("PostToolUse", ["tool_name": "Read"]), truncated: false, support: support)
        XCTAssertNotNil(HookIntake.readPending(file), "another tool finishing does not resolve it")
        HookIntake.record(agent: .claudeCode, input: payload("PostToolUse", ["tool_name": "Bash"]), truncated: false, support: support)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))

        HookIntake.record(agent: .claudeCode, input: ask, truncated: false, support: support)
        HookIntake.record(agent: .claudeCode, input: payload("Stop"), truncated: false, support: support)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testIncompleteRequestsAreNeverShownInPart() throws {
        let big = payload("PermissionRequest", ["tool_name": "Write", "tool_input": ["content": String(repeating: "x", count: 100_000)]])
        let (record, pending) = try XCTUnwrap(HookIntake.parse(agent: .codex, input: big, truncated: false, now: .now))
        XCTAssertEqual(record.tool, "Write")
        XCTAssertNil(pending?.detail)

        let cut = Data(#"{"session_id":"abc-123","cwd":"/tmp/project","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"echo \"session_id\":\"evil\"#.utf8)
        let (kept, request) = try XCTUnwrap(HookIntake.parse(agent: .claudeCode, input: cut, truncated: true, now: .now))
        XCTAssertEqual(kept.session, "abc-123")
        XCTAssertNil(request?.detail)
    }

    func testHiddenCharactersAreSpelledOut() {
        let text = HookIntake.detail(tool: "Bash", input: ["command": "ls \u{202E}txt.sh\u{1B}[2K"])
        XCTAssertEqual(text, "Bash\n\ncommand:\nls ⟨U+202E⟩txt.sh⟨U+001B⟩[2K")
    }

    func testMalformedInputIsIgnored() {
        let support = temporaryHome(self).appendingPathComponent("s")
        let bad: [Data] = [Data(), Data("nonsense".utf8), Data("[1,2]".utf8), Data(#"{"hook_event_name":"Stop"}"#.utf8),
                           payload("Stop", ["session_id": "../../etc"]), payload("Stop", ["session_id": "--help"]),
                           payload("Stop", ["cwd": "relative/path"]), payload("Stop", ["cwd": "/a\nb"]), payload("PreCompact"),
                           Data(String(repeating: "[", count: 100_000).utf8)]
        for input in bad { HookIntake.record(agent: .claudeCode, input: input, truncated: false, support: support) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: support.appendingPathComponent("inbox.jsonl").path))
    }

    func testHelperPrintsNothingAndAlwaysSucceeds() throws {
        let helper = Bundle(for: HookTests.self).bundleURL.deletingLastPathComponent().appendingPathComponent("swaypad-hook")
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: helper.path), "helper not built beside the tests")
        let home = temporaryHome(self)
        func run(_ arguments: [String], _ input: Data) throws -> (Int32, Int, TimeInterval) {
            let process = Process(), stdin = Pipe(), output = Pipe()
            process.executableURL = helper
            process.arguments = arguments
            process.environment = ["HOME": home.path]
            process.standardInput = stdin; process.standardOutput = output; process.standardError = output
            let began = Date()
            try process.run()
            try stdin.fileHandleForWriting.write(contentsOf: input)
            try stdin.fileHandleForWriting.close()
            let printed = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, printed.count, Date().timeIntervalSince(began))
        }
        for (arguments, input) in [(["claude"], payload("Stop")), (["codex"], payload("SessionStart")), (["claude"], Data("junk".utf8)),
                                   ([], Data()), (["other"], payload("Stop")), (["claude"], Data(count: HookIntake.maxInput + 100_000))] {
            let (status, printed, time) = try run(arguments, input)
            XCTAssertEqual(status, 0)
            XCTAssertEqual(printed, 0)
            XCTAssertLessThan(time, 3)
        }
        let inbox = EnginePaths(home: home, helper: helper).inbox
        XCTAssertEqual(HookIntake.drain(inbox).map(\.event), ["Stop", "SessionStart"])
    }
}
