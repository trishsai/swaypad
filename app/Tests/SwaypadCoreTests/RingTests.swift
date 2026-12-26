import XCTest
@testable import SwaypadCore

final class RingGestureTests: XCTestCase {
    private var travel = CGPoint.zero

    private func ring(_ change: (inout Ring) -> Void = { _ in }) -> GestureRecognizer {
        var ring = Ring((0..<8).map { control("s\($0)") })
        change(&ring)
        var r = GestureRecognizer(ring: ring)
        _ = r.handle(.landed(CGPoint(x: 0.2, y: 0.2)))
        travel = .zero
        return r
    }

    /// Puts the finger `reach` from where it landed, `degrees` clockwise from straight up.
    @discardableResult
    private func aim(_ r: inout GestureRecognizer, _ degrees: Double, _ reach: Double = 0.2) -> [GestureEffect] {
        let angle = degrees * .pi / 180
        let to = CGPoint(x: reach * sin(angle) / GestureTuning.padAspect, y: reach * cos(angle))
        let delta = CGPoint(x: to.x - travel.x, y: to.y - travel.y)
        travel = to
        return r.handle(.moved(delta: delta, touch: nil))
    }

    func testDirectionPicksOneOfEightFromWhereverTheFingerLanded() {
        for i in 0..<8 {
            var r = ring()
            aim(&r, Double(i) * 45)
            XCTAssertEqual(r.state.ring?.picked, i)
            XCTAssertEqual(r.ringPick?.label, "s\(i)")
            XCTAssertEqual(r.state.phase, .picked(needsClick: false))
        }
    }

    func testDeadZoneAndItsWayBack() {
        var r = ring()
        XCTAssertEqual(aim(&r, 0, 0.12), [])
        XCTAssertNil(r.state.ring?.picked)
        XCTAssertEqual(aim(&r, 0, 0.15), [.armed(control("s0")), .tick])
        aim(&r, 0, 0.1)
        XCTAssertEqual(r.state.ring?.picked, 0, "a little way back keeps the pick")
        XCTAssertEqual(aim(&r, 0, 0.05), [.tick])
        XCTAssertNil(r.state.ring?.picked)
        XCTAssertEqual(r.state.phase, .ready)
        XCTAssertEqual(r.handle(.ended), [.dropped(label: "s0", reason: "You moved back to the middle before releasing the key.")])
    }

    func testBordersHaveHysteresisAndOneTickPerChange() {
        var r = ring()
        aim(&r, 0)
        XCTAssertEqual(aim(&r, 27), [], "past halfway but not far enough")
        XCTAssertEqual(r.state.ring?.picked, 0)
        XCTAssertEqual(aim(&r, 31).filter { $0 == .tick }.count, 1)
        XCTAssertEqual(r.state.ring?.picked, 1)
        XCTAssertEqual(aim(&r, 18), [])
        XCTAssertEqual(r.state.ring?.picked, 1)
        aim(&r, 14)
        XCTAssertEqual(r.state.ring?.picked, 0)
        aim(&r, -40)
        XCTAssertEqual(r.state.ring?.picked, 7, "round the top")
    }

    func testReleaseRunsThePickOnce() {
        var r = ring()
        aim(&r, 90)
        XCTAssertEqual(r.handle(.ended), [.perform(control("s2"))])
        XCTAssertEqual(r.state.phase, .fired(nil, label: "s2"))
        XCTAssertEqual(r.handle(.ended), [])
    }

    func testEmptySlotsPickNothing() {
        var r = ring { $0[2] = nil }
        XCTAssertEqual(aim(&r, 90), [])
        XCTAssertNil(r.state.ring?.picked)
        XCTAssertEqual(r.handle(.ended), [])
    }

    func testRiskyActionsWaitForAClick() {
        let risky: [Control] = [control("sh", .release, .shell(name: "n", command: "ls", directory: nil)),
                                control("seq", .release, .sequence([.screenshot])),
                                control("test", .release, .agent(.runSavedTest)),
                                control("new", .release, .agent(.startSession)),
                                control("sure", .confirm, .screenshot)]
        for slot in risky {
            var r = ring { $0[0] = slot }
            aim(&r, 0)
            XCTAssertEqual(r.state.phase, .picked(needsClick: true), slot.label)
            XCTAssertEqual(r.handle(.ended), [.dropped(label: slot.label, reason: "You released the key without clicking, so it did not run.")])
            var again = ring { $0[0] = slot }
            aim(&again, 0)
            XCTAssertEqual(again.handle(.click), [.perform(slot)], slot.label)
            XCTAssertEqual(again.handle(.click), [])
            XCTAssertEqual(again.handle(.ended), [])
        }
        var r = ring()
        aim(&r, 0)
        XCTAssertEqual(r.handle(.click), [], "a click does nothing to a slot that runs on release")
    }

    func testLettingGoOfCommandRunsThePickThenNothingElseHappens() {
        var r = ring()
        aim(&r, 180)
        XCTAssertEqual(r.releaseRing(), [.perform(control("s4"))])
        XCTAssertEqual(aim(&r, 0), [])
        _ = r.handle(.lifted)
        _ = r.handle(.landed(.zero))
        XCTAssertEqual(aim(&r, 0), [])
        XCTAssertEqual(r.releaseRing(), [])
        XCTAssertEqual(r.handle(.ended), [])

        var risky = ring { $0[0] = control("sh", .release, .shell(name: "n", command: "ls", directory: nil)) }
        travel = .zero
        aim(&risky, 0)
        XCTAssertEqual(risky.releaseRing(), [.dropped(label: "sh", reason: "You let go of Command without clicking, so it did not run.")])
        XCTAssertEqual(risky.handle(.click), [])
        XCTAssertEqual(risky.handle(.ended), [])
    }

    func testCancelRunsNothing() {
        var r = ring()
        aim(&r, 45)
        XCTAssertEqual(r.handle(.cancelled(.emergency)), [.cancelled(.emergency, label: "s1")])
        XCTAssertNil(r.state.ring?.picked)
        XCTAssertEqual(r.handle(.ended), [])
    }

    func testLiftingKeepsThePickAndANewTouchStartsAgain() {
        var r = ring()
        aim(&r, 90)
        _ = r.handle(.lifted)
        XCTAssertEqual(r.state.ring?.picked, 2)
        _ = r.handle(.landed(.zero))
        XCTAssertNil(r.state.ring?.picked)
    }
}

/// The ring as a layer of a hold, through the engine.
@MainActor
final class RingEngineTests: XCTestCase {
    private var input: ScriptedInputSource!, actions: FakeActions!, system: FakeSystem!, engine: LiveEngine!

    override func setUp() async throws {
        let home = temporaryHome(self)
        let paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        input = ScriptedInputSource(); actions = FakeActions(); system = FakeSystem()
        engine = LiveEngine(input: input, paths: paths, defaults: defaults, volume: FakeVolume(), actions: actions,
                            system: system, runner: FakeRunner(), tools: AgentTools(), emergencyKey: false)
        engine.start()
    }

    private func land() { input.send(.landed(CGPoint(x: 0.5, y: 0.5))) }
    private func move(_ x: Double, _ y: Double) { input.send(.moved(delta: CGPoint(x: x, y: y), touch: nil)) }
    private func ran() async -> [String] { await engine.waitUntilIdle(); return actions.performed.map(\.label) }

    func testCommandBringsUpTheRingAndReleaseRunsIt() async {
        input.send(.began(shift: false), .command(true)); land(); move(0, 0.2)
        XCTAssertEqual(engine.field.ring?.picked, 0)
        XCTAssertEqual(engine.activeProfile.id, Ring.listID)
        input.send(.ended)
        let labels = await ran()
        XCTAssertEqual(labels, ["Screenshot"])
        XCTAssertEqual(engine.records.first?.profileName, "Ring")
    }

    func testLettingGoOfCommandRunsOnceAndTheRestOfTheHoldIsSpent() async {
        input.send(.began(shift: false)); land()
        input.send(.command(true)); move(0.2, 0)
        input.send(.command(false))
        var labels = await ran()
        XCTAssertEqual(labels, ["Play or pause"])
        move(-0.4, 0); input.send(.command(true), .command(false), .ended)
        labels = await ran()
        XCTAssertEqual(labels, ["Play or pause"])
    }

    func testAFingerThatIsOutIsNeverMovedToAnotherLayer() async {
        input.send(.began(shift: false)); land(); move(0.2, 0)
        input.send(.command(true))
        XCTAssertNil(engine.field.ring)
        XCTAssertEqual(engine.field.phase, .armed(.right))
        input.send(.command(false))
        var labels = await ran()
        XCTAssertTrue(labels.isEmpty, "letting Command go is not letting the key go")
        input.send(.ended)
        labels = await ran()
        XCTAssertEqual(labels, ["Forward"])
    }

    func testBackInTheMiddleThenNoCommandRunsNothing() async {
        input.send(.began(shift: false), .command(true)); land(); move(0, 0.2); move(0, -0.2)
        input.send(.command(false))
        XCTAssertNotNil(engine.field.ring, "the finger has moved, so the layer stays")
        move(0.2, 0)
        move(-0.2, 0)
        input.send(.ended)
        let labels = await ran()
        XCTAssertTrue(labels.isEmpty)
    }

    func testAnUntouchedRingGivesTheLayoutBackAndShiftIsRemembered() async {
        input.send(.began(shift: false)); land()
        input.send(.command(true))
        XCTAssertNotNil(engine.field.ring)
        input.send(.command(false))
        XCTAssertNil(engine.field.ring)
        XCTAssertEqual(engine.activeProfile.id, "safari")
        input.send(.command(true), .shift(true))
        XCTAssertNotNil(engine.field.ring, "Shift changes nothing while the ring is up")
        input.send(.command(false))
        XCTAssertEqual(engine.activeProfile.id, BuiltInProfiles.agentsID)
        input.send(.ended)
        let labels = await ran()
        XCTAssertTrue(labels.isEmpty)
    }

    func testEmergencyStopWinsOverAPickedSlot() async {
        input.send(.began(shift: false), .command(true)); land(); move(0, 0.2)
        engine.emergencyDisable()
        input.send(.command(false), .ended)
        let labels = await ran()
        XCTAssertTrue(labels.isEmpty)
        XCTAssertTrue(engine.isPaused)
    }

    func testWithBorrowedFocusAReleasedCommandWaitsForTheKey() async {
        input.borrowFocus(from: system.frontApp!)
        input.send(.began(shift: false), .command(true)); land(); move(0, 0.2)
        input.send(.command(false))
        XCTAssertEqual(engine.field.detail, "Runs when you let go")
        XCTAssertTrue(actions.performed.isEmpty)
        input.send(.ended)
        input.returnFocus()
        let labels = await ran()
        XCTAssertEqual(labels, ["Screenshot"])
    }

    func testARefusalIsSaidOnTheRingAndClearsOnTheNextSlot() async {
        actions.refusals["Screenshot"] = "Not now."
        input.send(.began(shift: false), .command(true)); land(); move(0, 0.2)
        await engine.waitUntilIdle()
        XCTAssertEqual(engine.field.phase, .blocked(reason: "Not now."))
        move(0.2, -0.2)
        XCTAssertEqual(engine.field.phase, .picked(needsClick: false))
    }

    func testTheUsersRingIsUsed() async {
        var ring = engine.ring
        ring[0] = control("Mine")
        engine.save(ring)
        input.send(.began(shift: false), .command(true)); land(); move(0, 0.2); input.send(.ended)
        let labels = await ran()
        XCTAssertEqual(labels, ["Mine"])
        engine.resetRing()
        XCTAssertEqual(engine.ring, BuiltInProfiles.ring)
    }
}
