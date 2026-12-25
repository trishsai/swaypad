import XCTest
@testable import SwaypadCore

@MainActor
private final class FakePower: PowerHolding {
    var until: Date?
    func hold(until: Date) { self.until = until }
    func release() { until = nil }
}

@MainActor
final class SmallThingsTests: XCTestCase {
    private func home() -> (EnginePaths, UserDefaults) {
        let home = temporaryHome(self)
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        return (EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook")), defaults)
    }

    func testKeptAwakeOnlyWhileASessionIsReportedWorking() throws {
        let (paths, defaults) = home()
        let e = LiveEngine(input: ScriptedInputSource(), paths: paths, defaults: defaults, volume: FakeVolume(), actions: FakeActions(),
                           system: FakeSystem(), runner: FakeRunner(), tools: AgentTools(), emergencyKey: false)
        let power = FakePower()
        e.power = power
        e.start()
        func hear(_ event: String, at date: Date = Date()) throws {
            PrivateFile.makeDirectory(paths.support)
            let record = HookRecord(agent: .codex, event: event, session: "abc", directory: "/tmp", date: date)
            try (try JSONEncoder().encode(record) + Data("\n".utf8)).write(to: paths.inbox)
            e.agents.readInbox()
        }
        try hear("UserPromptSubmit")
        XCTAssertNil(power.until, "off by default")
        e.keepAwakeWhileWorking = true
        XCTAssertEqual(try XCTUnwrap(power.until).timeIntervalSinceNow, 7200, accuracy: 10)
        e.isPaused = true
        XCTAssertNil(power.until)
        e.isPaused = false
        XCTAssertNotNil(power.until)
        try hear("Stop")
        XCTAssertNil(power.until)
        try hear("UserPromptSubmit", at: Date(timeIntervalSinceNow: -7300))
        XCTAssertNil(power.until, "two hours without an event")
        try hear("PostToolUse")
        XCTAssertNotNil(power.until)
        _ = e.handOver()
        XCTAssertNil(power.until)
    }

    /// The real assertion, read back from macOS, and let go again.
    func testThePowerAssertionIsMadeAndReleased() async throws {
        func held() async -> Bool {
            let out = await ProcessRunner().run(URL(fileURLWithPath: "/usr/bin/pmset"), ["-g", "assertions"], directory: nil, log: nil, timeout: 10)
            return out.map { String(decoding: $0.out, as: UTF8.self) }?.contains("pid \(ProcessInfo.processInfo.processIdentifier)(") == true
                && out.map { String(decoding: $0.out, as: UTF8.self) }?.contains(PowerAssertion.name) == true
        }
        let power = PowerAssertion()
        power.hold(until: Date() + 30)
        let during = await held()
        power.release()
        let after = await held()
        XCTAssertTrue(during)
        XCTAssertFalse(after)
    }

    func testMicrophoneIsOnlyReadHere() {
        // Toggling would change this Mac's microphone, so only the question is asked.
        switch Microphone.state() {
        case .success: break
        case .failure(let refusal): XCTAssertFalse(refusal.message.isEmpty)
        }
    }

    func testFigmaHasUndoAndRedoAlongTheBottom() {
        guard case .pair(let undo?, let redo?)? = BuiltInProfiles.all.first(where: { $0.id == "figma" })?.edges.bottom else { return XCTFail() }
        XCTAssertEqual([undo.commit, redo.commit], [.step, .step])
        XCTAssertEqual([undo.action, redo.action], [.keystroke(KeyStroke("⌘Z", keyCode: 6, command: true)),
                                                   .keystroke(KeyStroke("⇧⌘Z", keyCode: 6, command: true, shift: true))])
    }
}
