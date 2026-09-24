import XCTest
@testable import SwaypadCore

// Shapes as `codex app-server` and `agy usage --json` answered here, with made-up values.
private let codexReply = """
{"id":0,"result":{"userAgent":"x"}}
{"method":"skills/changed","params":{}}
{"id":1,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":38,"windowDurationMins":300,"resetsAt":1800000000},"secondary":{"usedPercent":120,"windowDurationMins":10080,"resetsAt":null}},"accountId":"a"}}

"""
private let agyReply = """
note: something printed first
{"status":"ok","command":{"name":"usage","data":{"groups":[{"name":"Models","buckets":[
  {"id":"a","window":"weekly","remaining_fraction":1,"reset_time":"2027-01-01T00:00:00Z"},
  {"id":"b","window":"5h","remaining_fraction":0.25,"reset_time":"2026-12-25T20:00:00.5Z"}]}]}}}
"""

@MainActor
final class LimitsTests: XCTestCase {
    func testWhatEachToolSays() {
        let now = Date()
        let codex = Limits.codex(Data(codexReply.utf8), now: now)
        XCTAssertEqual(codex.map(\.window), ["5 hours", "week"])
        XCTAssertEqual(codex.map(\.remaining), [0.62, 0])
        XCTAssertEqual(codex.first?.resetsAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertNil(codex.last?.resetsAt)
        let agy = Limits.agy(Data(agyReply.utf8), now: now)
        XCTAssertEqual(agy.map(\.window), ["week", "5 hours"])
        XCTAssertEqual(agy.map(\.remaining), [1, 0.25])
        XCTAssertEqual(agy.first?.name, "Models")
        XCTAssertTrue(agy.allSatisfy { $0.resetsAt != nil && $0.kind == .antigravity })
        XCTAssertFalse(Limits.codexAnswered(Data(#"{"id":0,"result":{}}"#.utf8)))
        XCTAssertTrue(Limits.codex(Data(#"{"id":1,"error":{"code":1}}"#.utf8), now: now).isEmpty)
        XCTAssertFalse(Limits.agyAnswered(Data(agyReply.dropLast(10).utf8)), "half an answer isn’t one")
    }

    func testAQuestionIsAnsweredWithStdinOpenAndGivesUpInTime() async {
        let sh = URL(fileURLWithPath: "/bin/sh")
        // Answers only if a second line can still be read, then waits to be ended.
        let answered = await ProcessRunner().ask(sh, ["-c", "read a; echo ready; sleep 30"], input: Data("hello\n".utf8), timeout: 5) { $0.contains(0x0A) }
        XCTAssertEqual(answered.map { String(decoding: $0, as: UTF8.self) }, "ready\n")
        let start = Date()
        let silent = await ProcessRunner().ask(sh, ["-c", "trap '' TERM; sleep 30 & wait; sleep 30"], input: nil, timeout: 1) { _ in false }
        XCTAssertNil(silent)
        XCTAssertLessThan(-start.timeIntervalSinceNow, 6, "even a program that ignores the first signal is ended")
        XCTAssertEqual(ProcessRunner.live, 0)
    }

    func testOffByDefaultAndReadOnlyWhenTheAgentLayerOpens() async throws {
        let home = temporaryHome(self)
        let paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        let runner = FakeRunner(), input = ScriptedInputSource()
        runner.outputs = ["codex": codexReply]
        let e = LiveEngine(input: input, paths: paths, defaults: defaults, volume: FakeVolume(), actions: FakeActions(), system: FakeSystem(),
                           runner: runner, tools: AgentTools(locate: { URL(fileURLWithPath: "/fake/\($0)") }), emergencyKey: false)
        e.start()
        input.send(.began(shift: true), .ended)
        await e.waitUntilIdle()
        XCTAssertFalse(e.limitsEnabled)
        XCTAssertTrue(runner.calls.isEmpty)
        e.limitsEnabled = true
        input.send(.began(shift: false), .ended) // Safari's layout
        await e.waitUntilIdle()
        XCTAssertTrue(runner.calls.isEmpty)
        input.send(.began(shift: true), .ended, .began(shift: true), .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(runner.calls, [["codex", "app-server"], ["agy", "usage", "--json"]], "not again within five minutes")
        XCTAssertEqual(e.limits.map(\.window), ["5 hours", "week"], "agy gave nothing, so adds nothing")
        e.limitsEnabled = false
        XCTAssertTrue(e.limits.isEmpty)
    }
}
