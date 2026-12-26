import XCTest
@testable import SwaypadCore

@MainActor
final class FakeVolume: VolumeControlling {
    var reading = VolumeReading(value: 0.4)
    var onChange: ((VolumeReading) -> Void)?
    var written: [Double] = []
    func refresh() {}
    func set(_ value: Double) { written.append(value); reading.value = value; onChange?(reading) }
}

@MainActor
final class FakeActions: ActionPerforming {
    var performed: [(label: String, app: String)] = []
    var brightness: [Int] = []
    var refusals: [String: String] = [:]
    var failing: Set<Action> = []
    func check(_ control: Control, in app: FrontApp) async -> String? { refusals[control.label] }
    func perform(_ control: Control, in app: FrontApp) async -> ActionResult {
        performed.append((control.label, app.name))
        if let reason = refusals[control.label] { return .failed(reason) }
        return failing.contains(control.action) ? .failed("It broke.") : .ok("Done.")
    }
    func stepBrightness(_ direction: Int) -> ActionResult { brightness.append(direction); return .ok("") }
}

@MainActor
final class FakeSystem: SystemMonitoring {
    var frontApp: FrontApp? = FrontApp(name: "Safari", bundleID: "com.apple.Safari", pid: 10)
    var pointer = CGPoint(x: 100, y: 200)
    var isTrusted = true
    var onFrontAppChange: (() -> Void)?
    var onInterrupt: ((CancelReason) -> Void)?
    var selection: String?
    private(set) var selectionReads = 0
    func selectedText(in app: FrontApp) -> String? { selectionReads += 1; return selection }
    func requestTrust() {}
    func snapshot() -> SystemSnapshot { var s = SystemSnapshot(); s.hasAccessibility = isTrusted; s.globeAction = 0; return s }
}

@MainActor
final class EngineTests: XCTestCase {
    private var input: ScriptedInputSource!, volume: FakeVolume!, actions: FakeActions!, system: FakeSystem!
    private var defaults: UserDefaults!, paths: EnginePaths!

    /// Settings live inside the temporary home, so nothing is left in the real Preferences folder.
    private func freshHome() {
        let home = temporaryHome(self)
        paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)
        defaults.set(false, forKey: "haptics")
    }

    private func engine(maxHold: Duration = .seconds(20), withInput: Bool = true) -> LiveEngine {
        if paths == nil { freshHome() }
        input = ScriptedInputSource(); volume = FakeVolume(); actions = FakeActions(); system = FakeSystem()
        let e = LiveEngine(input: withInput ? input : nil, paths: paths, defaults: defaults, volume: volume, actions: actions,
                           system: system, runner: FakeRunner(), tools: AgentTools(), emergencyKey: false, maxHold: maxHold)
        e.start()
        return e
    }
    private func hold(shift: Bool = false, at p: CGPoint = CGPoint(x: 0.5, y: 0.5)) { input.send(.began(shift: shift), .landed(p)) }
    private func move(_ x: Double, _ y: Double) { input.send(.moved(delta: CGPoint(x: x, y: y), touch: nil)) }

    func testVolumeShowsTheReadbackAndIsRecorded() {
        let e = engine()
        hold(at: CGPoint(x: 0.95, y: 0.3))
        XCTAssertTrue(e.isHeld)
        XCTAssertEqual(e.anchor, CGPoint(x: 100, y: 200))
        XCTAssertEqual(e.activeProfile.id, "safari")
        move(0, 0.04); move(0, 0.3)
        XCTAssertEqual(volume.written.last!, 0.4 + (0.34 - GestureTuning.lock) / GestureTuning.fullRange, accuracy: 0.001)
        XCTAssertEqual(e.field.value, volume.reading.value)
        input.send(.ended)
        XCTAssertFalse(e.isHeld)
        XCTAssertEqual(e.records.first?.explanation, "Volume set to 92%.")
    }

    func testReleaseActionRunsOnceAgainstTheAppThatWasInFront() async {
        let e = engine()
        hold()
        move(-0.2, 0)
        XCTAssertEqual(e.field.phase, .armed(.left))
        XCTAssertTrue(actions.performed.isEmpty)
        input.send(.ended, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(actions.performed.map(\.label), ["Back"])
        XCTAssertEqual(actions.performed.first?.app, "Safari")
        XCTAssertEqual(e.records.first?.outcome, .fired)
        XCTAssertEqual(e.records.first?.profileName, "Safari")
    }

    func testDisabledCommandIsSaidBeforeAndAfterRelease() async {
        let e = engine()
        actions.refusals["Forward"] = "Safari’s Forward command is switched off right now."
        hold()
        move(0.2, 0)
        await e.waitUntilIdle()
        XCTAssertEqual(e.field.phase, .blocked(reason: "Safari’s Forward command is switched off right now."))
        move(-0.19, 0)
        XCTAssertEqual(e.field.phase, .tracking(.right), "moving back clears the warning")
        move(0.19, 0)
        await e.waitUntilIdle()
        input.send(.ended)
        XCTAssertFalse(e.isHeld)
        await e.waitUntilIdle()
        XCTAssertEqual(e.records.first?.outcome, .blocked)
        XCTAssertEqual(e.field.phase, .blocked(reason: "Safari’s Forward command is switched off right now."))
    }

    func testRepeatedStepsAreOneLine() async {
        let e = engine()
        hold(at: CGPoint(x: 0.5, y: 0.95))
        move(0.12, 0); move(0.11, 0)
        await e.waitUntilIdle()
        XCTAssertEqual(actions.performed.map(\.label), ["Next tab", "Next tab"])
        XCTAssertEqual(e.records.count, 1)
        XCTAssertEqual(e.records.first?.explanation, "Done. Ran 2 times.")
        input.send(.ended)
    }

    func testAppChangeAndSleepCancel() async {
        let e = engine()
        hold()
        move(0.2, 0)
        system.frontApp = FrontApp(name: "Notes", bundleID: "com.apple.Notes", pid: 11)
        system.onFrontAppChange?()
        XCTAssertFalse(e.isHeld)
        XCTAssertEqual(input.cancelledHolds, 1)
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertTrue(actions.performed.isEmpty)
        XCTAssertEqual(e.records.first?.outcome, .cancelled)
        XCTAssertEqual(e.frontAppName, "Notes")
        hold(); move(0, 0.2)
        system.onInterrupt?(.sleep)
        XCTAssertFalse(e.isHeld)
        await e.waitUntilIdle()
        XCTAssertTrue(actions.performed.isEmpty)
    }

    func testLongHoldIsLetGo() async throws {
        let e = engine(maxHold: .milliseconds(40))
        hold()
        move(0.2, 0)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertFalse(e.isHeld)
        XCTAssertEqual(e.records.first?.explanation, CancelReason.timeout.explanation)
    }

    func testHandsOverWhatTheNextCopyNeeds() async {
        let e = engine()
        XCTAssertTrue(e.restartsWhenIdle)
        XCTAssertTrue(e.isIdle)
        XCTAssertGreaterThan(e.secondsSinceHold, 1000)
        hold()
        XCTAssertFalse(e.isIdle)
        XCTAssertEqual(e.secondsSinceHold, 0)
        move(-0.2, 0)
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertLessThan(e.secondsSinceHold, 5)
        e.selectedSessionID = "abc"
        let handover = e.handOver()
        XCTAssertNil(input.activationKey, "this copy no longer listens")
        XCTAssertEqual(handover.records, e.records)
        let next = engine()
        next.adopt(handover)
        XCTAssertEqual(next.records, e.records)
        XCTAssertEqual(next.selectedSessionID, "abc")
    }

    func testEmergencyStopStaysOff() {
        let e = engine()
        hold()
        e.emergencyDisable()
        XCTAssertFalse(e.isHeld)
        XCTAssertTrue(e.isPaused)
        XCTAssertNil(input.activationKey)
        hold()
        XCTAssertFalse(e.isHeld)
        XCTAssertTrue(engine().isPaused, "still off after a restart")
        XCTAssertNil(input.activationKey)
        let again = engine()
        again.isPaused = false
        XCTAssertEqual(input.activationKey, .rightOption, "the default needs no permission")
    }

    func testShiftOpensTheAgentLayerAndStepsThroughSessions() async {
        freshHome()
        for (id, folder, event) in [("a", "/p/Atlas", "Stop"), ("b", "/p/Orchard", "PermissionRequest")] {
            let payload = #"{"session_id":"\#(id)","cwd":"\#(folder)","hook_event_name":"\#(event)","tool_name":"Bash","tool_input":{"command":"ls"}}"#
            HookIntake.record(agent: .claudeCode, input: Data(payload.utf8), truncated: false, support: paths.support)
        }
        let e = engine()
        XCTAssertEqual(e.sessions.map(\.id), ["b", "a"])
        hold(shift: true, at: CGPoint(x: 0.5, y: 0.95))
        XCTAssertEqual(e.activeProfile.id, BuiltInProfiles.agentsID)
        move(0.12, 0)
        await e.waitUntilIdle()
        XCTAssertEqual(e.selectedSessionID, "a")
        XCTAssertEqual(e.field.title, "Atlas")
        XCTAssertEqual(e.field.detail, "Finished")
        input.send(.ended)

        var reviewed: AgentSession?
        e.onReviewPermission = { reviewed = $0 }
        hold(shift: true)
        move(0, 0.2)
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertEqual(reviewed?.id, "b")
        XCTAssertEqual(reviewed?.permissionDetail, "Bash\n\ncommand:\nls")

        e.agentLayerEnabled = false
        hold(shift: true)
        XCTAssertEqual(e.activeProfile.id, "safari")
    }

    private func front(_ name: String, _ bundleID: String) {
        system.frontApp = FrontApp(name: name, bundleID: bundleID, pid: 30)
        system.onFrontAppChange?()
    }

    func testInT3CodeShiftChoosesBetweenItsKeysAndTheAgentLayer() async {
        let e = engine()
        front("T3 Code", "com.t3tools.t3code")
        hold(at: CGPoint(x: 0.5, y: 0.95))
        XCTAssertEqual(e.activeProfile.id, "t3code")
        move(0.12, 0)
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertEqual(actions.performed.map(\.label), ["Next thread"])

        hold(shift: true)
        XCTAssertEqual(e.activeProfile.id, BuiltInProfiles.agentsID)
        input.send(.ended)

        hold()
        input.send(.shift(true))
        XCTAssertEqual(e.activeProfile.id, BuiltInProfiles.agentsID)
        input.send(.shift(false))
        XCTAssertEqual(e.activeProfile.id, "t3code")
        input.send(.ended)

        e.agentLayerEnabled = false
        hold(shift: true)
        XCTAssertEqual(e.activeProfile.id, "t3code")
    }

    func testInterruptingClaudeCodeNeedsAClick() async {
        let e = engine()
        let choice = BuiltInProfiles.terminalChoices[0]
        e.save(choice.switching(e.profiles.first { $0.id == choice.claudeCode }!, on: true))
        front("Terminal", "com.apple.Terminal")

        hold()
        XCTAssertEqual(e.activeProfile.id, choice.claudeCode)
        move(0, -0.2)
        XCTAssertEqual(e.field.phase, .needsConfirm(.down))
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertTrue(actions.performed.isEmpty)

        hold()
        move(0, -0.2)
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(actions.performed.map(\.label), ["Interrupt Claude"])
    }

    func testSavedTestAlwaysNeedsAClick() {
        var p = BuiltInProfiles.all.first { $0.id == BuiltInProfiles.agentsID }!
        p.centre.vertical = .pair(negative: control("Run", .step, .sequence([.agent(.runSavedTest)])), positive: nil)
        p.click = control("Run", .release, .agent(.runSavedTest))
        guard case .pair(let n, _)? = p.guardingTests.centre.vertical else { return XCTFail() }
        XCTAssertEqual(n?.commit, .confirm)
        XCTAssertNil(p.guardingTests.click)
    }

    func testSequenceStopsAtTheFirstFailure() async {
        let e = engine()
        var p = e.profiles.first { $0.id == "safari" }!
        p.click = control("Both", .release, .sequence([.media(.next), .media(.previous), .screenshot]))
        e.save(p)
        hold()
        actions.failing = [.media(.previous)]
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(actions.performed.count, 2)
        XCTAssertEqual(e.records.first?.outcome, .blocked)
        XCTAssertEqual(e.records.first?.explanation, "Step 2 failed. It broke. The steps after it did not run.")
    }

    func testWorksWithoutACaptureLayer() throws {
        let e = engine(withInput: false)
        XCTAssertTrue(e.systemConflicts.contains { $0.id == "capture" })
        XCTAssertEqual(e.activeProfile.id, "safari")
        e.leftHanded = true
        XCTAssertEqual(e.activeProfile.edges.left, .continuous(.volume))
        e.globalSensitivity = 1.5
        e.testCommands = ["/p/Atlas": "npm test"]
        XCTAssertEqual(try e.importProfiles(e.exportProfiles(["safari"])).count, 1)
        XCTAssertEqual(e.agentIntegrations.map(\.kind), AgentKind.allCases)
        XCTAssertFalse(e.agentIntegrations.contains(where: \.isAvailable), "no tools were handed in")
        XCTAssertThrowsError(try e.installIntegration(.t3), "no t3 command")
        XCTAssertThrowsError(try e.installIntegration(.claudeCode), "no helper in the temporary home")
        let again = engine(withInput: false)
        XCTAssertEqual(again.globalSensitivity, 1.5)
        XCTAssertEqual(again.testCommands, ["/p/Atlas": "npm test"])
        XCTAssertTrue(again.leftHanded)
    }

    // MARK: Staying asleep

    func testNothingWakesUpWithoutAReason() {
        let e = engine()
        XCTAssertFalse(e.isPolling, "no window, no integration to ask, nothing failed")
        e.isInterfaceVisible = true
        XCTAssertTrue(e.isPolling, "an open window shows permission and conflicts as they are")
        e.isInterfaceVisible = false
        XCTAssertFalse(e.isPolling)
    }

    func testAnAgentThatHasToBeAskedKeepsPolling() {
        freshHome()
        defaults.set(true, forKey: "t3Enabled")
        let e = engine()
        XCTAssertTrue(e.isPolling)
        e.isPaused = true
        XCTAssertFalse(e.isPolling)
        e.isPaused = false
        XCTAssertTrue(e.isPolling)
        XCTAssertNoThrow(try e.removeIntegration(.t3))
        XCTAssertFalse(e.isPolling)
    }

    // MARK: A capture layer that takes focus

    private let safari = FrontApp(name: "Safari", bundleID: "com.apple.Safari", pid: 10)
    private var swaypad: FrontApp { FrontApp(name: "Swaypad", bundleID: "app.swaypad.Swaypad", pid: ProcessInfo.processInfo.processIdentifier) }

    /// What happens on the focus path: the source takes the keyboard, then macOS says Swaypad is in front.
    private func borrowingHold(_ e: LiveEngine, at p: CGPoint) {
        input.borrowFocus(from: safari)
        input.send(.began(shift: false))
        system.frontApp = swaypad
        system.onFrontAppChange?()
        input.send(.landed(p))
    }
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    func testActivatingOurselvesIsNotAChangeOfApp() {
        let e = engine()
        borrowingHold(e, at: CGPoint(x: 0.5, y: 0.5))
        XCTAssertTrue(e.isHeld)
        XCTAssertEqual(e.frontAppName, "Safari")
        XCTAssertEqual(e.frontBundleID, "com.apple.Safari")
        XCTAssertEqual(e.activeProfile.id, "safari")
        XCTAssertEqual(input.cancelledHolds, 0)
    }

    func testAThirdAppStillCancels() {
        let e = engine()
        borrowingHold(e, at: CGPoint(x: 0.5, y: 0.5))
        move(0.2, 0)
        system.frontApp = FrontApp(name: "Notes", bundleID: "com.apple.Notes", pid: 11)
        system.onFrontAppChange?()
        XCTAssertFalse(e.isHeld)
        XCTAssertEqual(e.records.first?.explanation, CancelReason.appChanged.explanation)
    }

    func testPressedWhileStillActiveTheTargetIsTheBorrowedApp() {
        let e = engine()
        system.frontApp = swaypad
        input.borrowFocus(from: safari)
        input.send(.began(shift: false))
        XCTAssertEqual(e.activeProfile.id, "safari")
    }

    func testStepShortcutsWaitForTheKeyboardAndNoneAreLost() async {
        let e = engine()
        borrowingHold(e, at: CGPoint(x: 0.5, y: 0.95))
        move(0.12, 0); move(0.11, 0); move(0.11, 0)
        await settle()
        XCTAssertTrue(actions.performed.isEmpty, "nothing is typed while Swaypad is in front")
        XCTAssertEqual(e.field.detail, "3 times when you let go")
        input.send(.ended)
        await settle()
        XCTAssertTrue(actions.performed.isEmpty, "nor before the app is really back")
        system.frontApp = safari
        input.returnFocus()
        await e.waitUntilIdle()
        XCTAssertEqual(actions.performed.map(\.label), ["Next tab", "Next tab", "Next tab"])
        XCTAssertEqual(actions.performed.map(\.app), ["Safari", "Safari", "Safari"])
        XCTAssertEqual(e.records.first?.explanation, "Done. Ran 3 times.")
    }

    func testReleaseActionWaitsForTheKeyboard() async {
        let e = engine()
        borrowingHold(e, at: CGPoint(x: 0.5, y: 0.5))
        move(-0.2, 0)
        input.send(.ended)
        await settle()
        XCTAssertTrue(actions.performed.isEmpty)
        input.returnFocus()
        await e.waitUntilIdle()
        XCTAssertEqual(actions.performed.map(\.label), ["Back"])
    }

    func testNothingIsTypedWhenTheKeyboardCannotBeReturned() async {
        let e = engine()
        borrowingHold(e, at: CGPoint(x: 0.5, y: 0.5))
        move(-0.2, 0)
        input.send(.ended)
        input.returnFocus(false)
        await e.waitUntilIdle()
        XCTAssertTrue(actions.performed.isEmpty)
        XCTAssertEqual(e.records.first?.outcome, .blocked)
        XCTAssertEqual(e.records.first?.explanation, "Swaypad couldn’t give Safari the keyboard back, so nothing was pressed. Click Safari and try again.")
    }

    func testCancellingDropsQueuedShortcuts() async {
        let e = engine()
        borrowingHold(e, at: CGPoint(x: 0.5, y: 0.95))
        move(0.12, 0); move(0.11, 0)
        e.emergencyDisable()
        input.returnFocus()
        await e.waitUntilIdle()
        XCTAssertTrue(actions.performed.isEmpty)
        XCTAssertEqual(e.records.first?.label, "Queued shortcuts")
        XCTAssertEqual(e.records.first?.outcome, .cancelled)
    }

    func testARefusedTrackpadIsSaidOutLoud() {
        let e = engine()
        hold()
        input.send(.cancelled(.noFocus))
        XCTAssertFalse(e.isHeld)
        XCTAssertEqual(e.field.phase, .blocked(reason: CancelReason.noFocus.explanation))
        XCTAssertEqual(e.records.first?.explanation, CancelReason.noFocus.explanation)
    }

    func testRecordsAreCapped() {
        let e = engine()
        // Up and down in turn, so the level never sits at an end where nothing changes.
        for i in 0..<60 { hold(at: CGPoint(x: 0.95, y: 0.5)); move(0, i % 2 == 0 ? 0.1 : -0.1); input.send(.ended) }
        XCTAssertEqual(e.records.count, 50)
        e.clearRecords()
        XCTAssertTrue(e.records.isEmpty)
    }
}
