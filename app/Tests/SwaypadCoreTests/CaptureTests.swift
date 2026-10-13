import XCTest
@testable import SwaypadCore

/// A Mac that does what it is told and remembers it.
@MainActor
private final class FakeHost: InputHost {
    var signal: ((HostSignal) -> Void)?
    var now: TimeInterval = 100
    var isTrusted = false
    let selfPID: pid_t = 1
    static let safari = FrontApp(name: "Safari", bundleID: "com.apple.Safari", pid: 10)
    static let notes = FrontApp(name: "Notes", bundleID: "com.apple.Notes", pid: 11)
    static let me = FrontApp(name: "Swaypad", bundleID: "app.swaypad.Swaypad", pid: 1)
    var frontApp: FrontApp? = FakeHost.safari
    var lastOtherApp: FrontApp? = FakeHost.notes
    var hasVisibleWindow = false
    var isActive = false
    var hasFocus: Bool { isActive }
    /// false: macOS ignores the request to activate.
    var grantsFocus = true
    var returnsFocus = true
    var keys = Set<KeyPart>()
    var presses: UInt32 = 0
    var tapAvailable = true
    var log: [String] = []
    var ticking = false
    func polledKeys() -> Set<KeyPart> { keys }
    func keyPressCount() -> UInt32 { presses }
    func listen(_ key: ActivationKey) throws {}
    func unlisten() {}
    func setTicking(_ on: Bool) { ticking = on }
    func showPanel() { log.append("show") }
    func takeFocus() {
        log.append("take")
        if grantsFocus { isActive = true; frontApp = FakeHost.me }
    }
    func hidePanel() { log.append("hide") }
    func giveFocus(to app: FrontApp, retry: Bool) {
        log.append("give \(app.pid)")
        if returnsFocus { isActive = false; frontApp = app }
    }
    func captureEnded() { log.append("done") }
    func startTap() -> Bool { if tapAvailable { log.append("tap on") }; return tapAvailable }
    func stopTap() { log.append("tap off") }
    func freezePointer() { log.append("freeze") }
    func holdPointer() {}
    func releasePointer() { log.append("unfreeze") }
}

@MainActor
final class CaptureTests: XCTestCase {
    private var host: FakeHost!, input: TrackpadInput!, events: [InputEvent] = []
    private var defaults: UserDefaults!
    private var ownerAtBegin: FrontApp?

    private func make(_ key: ActivationKey = .hotKey, trusted: Bool = false, os: String = "15.6") throws {
        if defaults == nil { defaults = UserDefaults(suiteName: temporaryHome(self).appendingPathComponent("defaults").path) }
        host = FakeHost(); host.isTrusted = trusted
        input = TrackpadInput(host: host, defaults: defaults, log: InputLog(url: nil), system: os)
        events = []
        input.onEvent = { [unowned self] event in
            if case .began = event { ownerAtBegin = input.focusOwner; XCTAssertEqual(host.log.filter { $0 == "take" }.count, host.log.filter { $0 == "hide" }.count, "the engine reads the front app before we take its place") }
            events.append(event)
        }
        try input.start(key)
    }
    private func press(shift: Bool = false) { host.signal?(.hotKey(down: true, shift: shift)) }
    private func release() { host.signal?(.hotKey(down: false, shift: false)) }
    private func tick(_ times: Int = 1, after: TimeInterval = 1.0 / 60) {
        for _ in 0..<times { host.now += after; host.signal?(.tick) }
    }
    private func finger(_ id: Int, _ x: Double, _ y: Double, down: Bool = true) -> TouchSample {
        TouchSample(id: id, position: CGPoint(x: x, y: y), isDown: down)
    }
    private func touch(_ samples: TouchSample...) { host.signal?(.touches(samples)) }

    func testTheHotKeyGetsTheGuideReadyOnControlOption() throws {
        try make()
        var announced = 0
        input.onPending = { announced += 1 }
        host.signal?(.modifiers([.control]))
        host.signal?(.modifiers([.control, .option, .command]))
        XCTAssertEqual(announced, 0)
        host.signal?(.modifiers([.control, .option]))
        XCTAssertEqual(announced, 1)
        XCTAssertEqual(events, [], "only the hot key starts a hold")
        tick(30)
        XCTAssertEqual(events, [])
        press()
        release()
        XCTAssertEqual(events.last, .ended)
    }

    // MARK: The focus path

    func testAHoldTakesFocusAndGivesItBack() throws {
        try make()
        press()
        XCTAssertEqual(events, [.began(shift: false)])
        XCTAssertEqual(ownerAtBegin, FakeHost.safari)
        XCTAssertEqual(host.log, ["show", "take"])
        tick(3)
        press()
        XCTAssertEqual(events.count, 1, "a repeated press is swallowed")
        touch(finger(7, 0.9, 0.3))
        touch(finger(7, 0.9, 0.5))
        XCTAssertEqual(host.log.last, "freeze", "the pointer is left alone until something moves")
        release()
        XCTAssertEqual(events.last, .ended)
        XCTAssertEqual(Array(host.log.suffix(3)), ["unfreeze", "hide", "give 10"])
        XCTAssertEqual(input.focusOwner, FakeHost.safari, "still borrowed until it is seen to be back")
        tick(3)
        XCTAssertNil(input.focusOwner)
        XCTAssertEqual(host.log.last, "done")
        XCTAssertFalse(host.ticking)
    }

    func testOneFingerIsFollowed() throws {
        try make()
        press()
        touch(finger(1, 0.5, 0.5))
        touch(finger(1, 0.5, 0.75), finger(2, 0.1, 0.1))
        touch(finger(1, 0.5, 0.75), finger(2, 0.9, 0.9))
        touch(finger(1, 0.5, 0.75, down: false), finger(2, 0.9, 0.9))
        XCTAssertEqual(Array(events.dropFirst()), [.landed(CGPoint(x: 0.5, y: 0.5)),
                                                   .moved(delta: CGPoint(x: 0, y: 0.25), touch: CGPoint(x: 0.5, y: 0.75)),
                                                   .lifted], "the second finger neither moves the value nor takes over")
        touch(finger(2, 0.9, 0.9, down: false))
        touch(finger(3, 0.2, 0.2))
        XCTAssertEqual(events.last, .landed(CGPoint(x: 0.2, y: 0.2)))
        host.signal?(.click)
        XCTAssertEqual(events.last, .click)
    }

    func testAMissedReleaseIsSeenByPolling() throws {
        try make()
        press()
        host.keys = [.control, .option, .space]
        tick(3)
        host.keys = [.control, .option]
        tick()
        XCTAssertNotEqual(events.last, .ended, "one odd reading is not a release")
        tick()
        XCTAssertEqual(events.last, .ended)
        release()
        XCTAssertEqual(events.filter { $0 == .ended }.count, 1)
    }

    func testKeysThatPollingNeverShowedCannotRelease() throws {
        try make()
        press()
        tick(30)
        XCTAssertEqual(events, [.began(shift: false)])
    }

    func testLettingGoOfAModifierIsARelease() throws {
        try make()
        press()
        host.signal?(.modifiers([.control, .option, .shift]))
        XCTAssertEqual(events.last, .shift(true))
        host.signal?(.modifiers([.control, .option]))
        XCTAssertEqual(events.last, .shift(false))
        host.signal?(.modifiers([.option]))
        XCTAssertEqual(events.last, .ended)
    }

    func testShiftAtThePressIsKept() throws {
        try make()
        press(shift: true)
        tick(5)
        XCTAssertEqual(events, [.began(shift: true)], "a poll that sees no keys says nothing about Shift")
    }

    func testAnotherKeyOrALostTrackpadCancels() throws {
        try make()
        press()
        host.signal?(.key)
        XCTAssertEqual(events.last, .cancelled(.otherKey))
        XCTAssertTrue(host.log.contains("hide"))
        tick(3)
        press()
        host.signal?(.interrupted)
        XCTAssertEqual(events.last, .cancelled(.captureLost))
    }

    func testRefusedFocusIsRetriedThenReported() throws {
        try make()
        host.grantsFocus = false
        press()
        tick(20)
        XCTAssertEqual(host.log.filter { $0 == "take" }.count, 2)
        tick(20)
        XCTAssertEqual(events.last, .cancelled(.noFocus))
        XCTAssertTrue(host.log.contains("hide"))
        tick(20)
        XCTAssertNil(input.focusOwner)
    }

    func testFocusTakenAwayMidHoldCancels() throws {
        try make()
        press()
        tick(3)
        host.isActive = false
        tick()
        XCTAssertEqual(events.last, .cancelled(.captureLost))
    }

    func testAHoldNeverOutlivesTheLimit() throws {
        try make()
        press()
        tick()
        tick(after: TrackpadInput.holdLimit)
        XCTAssertEqual(events.last, .cancelled(.timeout))
        XCTAssertTrue(host.log.contains("hide"))
    }

    func testStoppingMidHoldLetsEverythingGo() throws {
        try make()
        press()
        touch(finger(1, 0.5, 0.5))
        touch(finger(1, 0.5, 0.6))
        input.stop()
        XCTAssertEqual(Array(host.log.suffix(3)), ["unfreeze", "hide", "give 10"])
        input.cancelHold(.appChanged)
        press()
        XCTAssertEqual(events.filter { $0 == .began(shift: false) }.count, 1, "no longer listening")
    }

    // MARK: Handing the keyboard back

    func testTheGateStaysShutUntilTheAppIsBack() async throws {
        try make()
        press()
        tick(3)
        host.returnsFocus = false
        release()
        let answer = Task { await input.focusReturned() }
        await Task.yield()
        tick(100)
        XCTAssertGreaterThan(host.log.filter { $0 == "give 10" }.count, 1, "asked again")
        let returned = await answer.value
        XCTAssertFalse(returned, "gave up, so nothing may be typed")
        XCTAssertNil(input.focusOwner)
    }

    func testTheGateOpensWhenTheAppIsBack() async throws {
        try make()
        press()
        tick(3)
        let answer = Task { await input.focusReturned() }
        await Task.yield()
        release()
        tick(3)
        let returned = await answer.value
        XCTAssertTrue(returned)
    }

    func testAnAppTheUserMovedToIsLeftAlone() async throws {
        try make()
        press()
        tick(3)
        host.frontApp = FakeHost.notes
        input.cancelHold(.appChanged)
        XCTAssertFalse(host.log.contains("give 10"))
        let answer = Task { await input.focusReturned() }
        await Task.yield()
        tick()
        let returned = await answer.value
        XCTAssertFalse(returned)
        XCTAssertFalse(host.log.contains("give 10"))
    }

    func testAQuickTapWaitsForALateActivation() throws {
        try make()
        host.grantsFocus = false // still on its way
        press()
        release()
        tick(10)
        XCTAssertEqual(input.focusOwner, FakeHost.safari, "too soon to call it returned")
        host.isActive = true; host.frontApp = FakeHost.me // and now it lands
        tick(20)
        XCTAssertEqual(host.frontApp, FakeHost.safari, "handed back again")
        XCTAssertNil(input.focusOwner)
    }

    func testPressingAgainBeforeTheReturnKeepsTheSameTarget() throws {
        try make()
        press()
        tick(3)
        host.returnsFocus = false
        release()
        XCTAssertEqual(host.frontApp, FakeHost.me)
        press()
        XCTAssertEqual(input.focusOwner, FakeHost.safari)
    }

    func testOurOwnWindowInFrontNeedsNoBorrowing() throws {
        try make()
        host.frontApp = FakeHost.me; host.hasVisibleWindow = true; host.isActive = true
        press()
        XCTAssertNil(input.focusOwner)
        XCTAssertEqual(host.log, ["show", "take"])
        release()
        XCTAssertFalse(host.log.contains { $0.hasPrefix("give") })
    }

    func testFrontWithNoWindowTargetsTheAppBefore() throws {
        try make()
        host.frontApp = FakeHost.me
        press()
        XCTAssertEqual(input.focusOwner, FakeHost.notes)
    }

    // MARK: Modifier keys

    func testNoKeyNeedsAccessibility() {
        for key in ActivationKey.allCases { XCTAssertNoThrow(try make(key)) }
    }

    func testRightOptionStartsWithoutPermission() throws {
        try make(.rightOption)
        host.keys = [.option, .rightOption]
        host.signal?(.modifiers(host.keys))
        tick(after: TrackpadInput.chordDelay)
        XCTAssertEqual(events, [.began(shift: false)])
        host.keys = []
        host.signal?(.modifiers([]))
        XCTAssertEqual(events.last, .ended)
    }

    func testAModifierMustBeHeldAloneForAMoment() throws {
        try make(.controlOption, trusted: true)
        host.tapAvailable = false
        host.keys = [.control, .option]
        host.signal?(.modifiers(host.keys))
        tick()
        XCTAssertEqual(events, [])
        tick(after: TrackpadInput.chordDelay)
        XCTAssertEqual(events, [.began(shift: false)])
        host.keys = []
        host.signal?(.modifiers([]))
        XCTAssertEqual(events.last, .ended)

        events = []
        tick(3)
        host.keys = [.control, .option]
        host.signal?(.modifiers(host.keys))
        host.presses += 1 // ⌃⌥ plus a letter is somebody's shortcut
        tick(after: 1)
        host.signal?(.modifiers(host.keys))
        tick(after: 1)
        XCTAssertEqual(events, [], "not until the chord has been let go")
        host.signal?(.modifiers([]))
        host.signal?(.modifiers([.control, .option]))
        tick(after: 1)
        XCTAssertEqual(events, [.began(shift: false)])
    }

    func testKeysGoingDownAreAnnouncedOnceBeforeTheHold() throws {
        try make(.rightOption)
        var announced = 0
        input.onPending = { [unowned self] in announced += 1; XCTAssertEqual(events, []) }
        host.keys = [.option, .rightOption]
        host.signal?(.modifiers(host.keys))
        host.signal?(.modifiers(host.keys))
        XCTAssertEqual(announced, 1)
        tick(after: TrackpadInput.chordDelay)
        XCTAssertEqual(events, [.began(shift: false)])
    }

    // MARK: The event tap

    func testTheTapLeavesFocusWhereItIs() throws {
        try make(trusted: true)
        press()
        XCTAssertNil(input.focusOwner)
        XCTAssertEqual(host.log, ["tap on"])
        touch(finger(1, 0.5, 0.5))
        host.signal?(.motion)
        tick(60)
        release()
        XCTAssertFalse(host.log.contains("show"))
        XCTAssertEqual(host.log.last, "done")
    }

    func testATapThatShowsNoFingerIsLeftForGood() throws {
        try make(trusted: true)
        press()
        for _ in 0..<5 { host.signal?(.motion) }
        tick()
        XCTAssertFalse(host.log.contains("show"), "not at once")
        tick(30)
        XCTAssertTrue(host.log.contains("tap off"))
        XCTAssertEqual(host.log.suffix(2), ["show", "take"])
        XCTAssertEqual(input.focusOwner, FakeHost.safari)
        release()
        tick(3)

        try make(trusted: true)
        press()
        XCTAssertEqual(host.log, ["show", "take"], "remembered")
        release()
        tick(3)

        try make(trusted: true, os: "16.0")
        press()
        XCTAssertEqual(host.log, ["tap on"], "worth another try after a macOS update")
    }

    func testATapThatOnceWorkedIsNotGivenUpOn() throws {
        try make(trusted: true)
        press()
        touch(finger(1, 0.5, 0.5))
        release()
        press()
        for _ in 0..<5 { host.signal?(.motion) } // an external mouse, say
        tick(40)
        release()
        tick(3)
        host.log = []
        press()
        XCTAssertEqual(host.log, ["tap on"])
    }

    // MARK: Pieces

    func testRightCommandWithTheKeyOpensTheRingAndLettingItGoIsSaid() throws {
        try make(.rightOption)
        let down: Set<KeyPart> = [.option, .rightOption, .command, .rightCommand]
        host.keys = down
        host.signal?(.modifiers(down))
        tick(14)
        XCTAssertEqual(events, [.began(shift: false), .command(true)])
        host.keys = [.option, .rightOption]
        host.signal?(.modifiers([.option, .rightOption]))
        XCTAssertEqual(events.last, .command(false))
        host.keys = []
        host.signal?(.modifiers([]))
        XCTAssertEqual(events.last, .ended)
    }

    func testCommandAddedLaterIsSeenByPollingOnlyAfterTwoReadings() throws {
        try make(.rightOption)
        host.keys = [.option, .rightOption]
        host.signal?(.modifiers([.option, .rightOption]))
        tick(14)
        XCTAssertEqual(events, [.began(shift: false)])
        host.keys = [.option, .rightOption, .command]
        tick()
        XCTAssertEqual(events.last, .command(true), "either Command")
        host.keys = [.option, .rightOption]
        tick()
        XCTAssertEqual(events.last, .command(true), "one reading is not enough to run something")
        tick()
        XCTAssertEqual(events.last, .command(false))
    }

    func testACommandThatPollingNeverSawIsNotReportedUp() throws {
        try make(.rightOption)
        host.keys = [.option, .rightOption]
        host.signal?(.modifiers([.option, .rightOption]))
        tick(14)
        host.signal?(.modifiers([.option, .rightOption, .command]))
        tick(5)
        XCTAssertEqual(events.last, .command(true))
    }

    func testCommandJoiningAKeyOnItsWayOpensTheRing() throws {
        try make(.rightOption)
        host.keys = [.option, .rightOption]
        host.signal?(.modifiers([.option, .rightOption]))
        host.keys.insert(.command)
        host.signal?(.modifiers(host.keys))
        tick(14)
        XCTAssertEqual(events, [.began(shift: false), .command(true)])
    }

    func testWithControlOptionCommandIsAddedOnceTheGuideIsUp() throws {
        try make(.controlOption)
        host.keys = [.control, .option]
        host.signal?(.modifiers([.control, .option]))
        tick(14)
        host.signal?(.modifiers([.control, .option, .command]))
        XCTAssertEqual(events, [.began(shift: false), .command(true)])
    }

    func testWhichChordsCanStart() {
        XCTAssertTrue(ActivationKey.globe.canStart([.function, .shift]))
        XCTAssertFalse(ActivationKey.globe.canStart([.function, .command]))
        XCTAssertTrue(ActivationKey.rightOption.canStart([.rightOption, .option]))
        XCTAssertFalse(ActivationKey.rightOption.canStart([.option]), "the left key is not it")
        XCTAssertFalse(ActivationKey.controlOption.canStart([.control, .option, .command]))
    }

    func testWhichActionsWaitForTheKeyboard() {
        XCTAssertTrue(Action.keystroke(KeyStroke("⌘T", keyCode: 17, command: true)).waitsForFocus)
        XCTAssertTrue(Action.agent(.openSession).waitsForFocus, "or handing focus back would cover what it opened")
        XCTAssertTrue(Action.sequence([.media(.next), .screenshot]).waitsForFocus)
        XCTAssertFalse(Action.agent(.nextSession).waitsForFocus)
        XCTAssertFalse(Action.media(.next).waitsForFocus)
    }

    func testTheLogStaysSmall() throws {
        let url = temporaryHome(self).appendingPathComponent("Logs/input.log")
        let log = InputLog(url: url, limit: 2_000)
        for i in 0..<200 { log.line("line \(i)") }
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertLessThanOrEqual(text.utf8.count, 2_000)
        XCTAssertTrue(text.hasSuffix("line 199\n"))
        XCTAssertTrue(text.hasPrefix("20"), "starts at a whole line")
    }
}

/// Command, which brings up the ring.
@MainActor
final class CommandCaptureTests: XCTestCase {
    func testRightCommandMayComeWithRightOptionButNoOtherCommandStartsAHold() {
        XCTAssertTrue(ActivationKey.rightOption.canStart([.rightOption, .option, .command, .rightCommand]))
        XCTAssertFalse(ActivationKey.rightOption.canStart([.rightOption, .option, .command]))
        XCTAssertFalse(ActivationKey.globe.canStart([.function, .command, .rightCommand]))
        XCTAssertFalse(ActivationKey.controlOption.canStart([.control, .option, .command, .rightCommand]))
        XCTAssertTrue(ActivationKey.rightOption.stillPending([.rightOption, .option, .command]), "either Command, once under way")
        XCTAssertTrue(ActivationKey.globe.stillPending([.function, .command]))
        XCTAssertFalse(ActivationKey.controlOption.stillPending([.control, .option, .command]), "that is another shortcut")
        XCTAssertFalse(ActivationKey.rightOption.stillPending([.command]))
    }

    func testRightCommandIsToldFromLeft() {
        XCTAssertTrue(MacInputHost.parts(CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x10)).contains(.rightCommand))
        XCTAssertFalse(MacInputHost.parts(CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x08)).contains(.rightCommand))
    }
}
