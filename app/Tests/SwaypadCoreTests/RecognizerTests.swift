import XCTest
@testable import SwaypadCore

final class RecognizerTests: XCTestCase {
    private let profile = Profile(id: "t", name: "Test", mode: .custom, bundleIDs: [],
        centre: Field(vertical: .pair(negative: control("Down", .confirm), positive: control("Up", .release)),
                      horizontal: .pair(negative: control("Previous", .step), positive: control("Next", .step))),
        edges: Edges(left: .continuous(.brightness), right: .continuous(.volume),
                     top: .pair(negative: nil, positive: control("Only forward", .step)),
                     bottom: .pair(negative: control("Back"), positive: control("Forward"))),
        click: control("Click"))

    private func start(at p: CGPoint? = CGPoint(x: 0.5, y: 0.5), volume: Double? = 0.4, sensitivity: Double = 1, leftHanded: Bool = false) -> GestureRecognizer {
        var r = GestureRecognizer(profile: profile, sensitivity: sensitivity, leftHanded: leftHanded)
        r.volume = volume
        _ = r.handle(.landed(p))
        return r
    }
    private func move(_ r: inout GestureRecognizer, _ dx: Double, _ dy: Double) -> [GestureEffect] {
        r.handle(.moved(delta: CGPoint(x: dx, y: dy), touch: nil))
    }
    private func performed(_ effects: [GestureEffect]) -> [String] {
        effects.compactMap { if case .perform(let c) = $0 { c.label } else { nil } }
    }
    private func volumes(_ effects: [GestureEffect]) -> [Double] {
        effects.compactMap { if case .setVolume(let v) = $0 { v } else { nil } }
    }

    func testAreaFollowsWhereTheFingerLands() {
        let cases: [(Double, Double, Area)] = [(0.5, 0.5, .centre), (0.05, 0.5, .left), (0.95, 0.5, .right), (0.5, 0.95, .top), (0.5, 0.05, .bottom),
                                               (0.19, 0.5, .centre), (0.17, 0.5, .left), (0.05, 0.05, .left), (0.95, 0.95, .right), (0.1, 0.02, .bottom)]
        for (x, y, area) in cases { XCTAssertEqual(start(at: CGPoint(x: x, y: y)).state.area, area, "\(x),\(y)") }
        XCTAssertEqual(start(at: nil).state.area, .centre)
    }

    func testAreaStaysFixedAfterSlidingOff() {
        var r = start(at: CGPoint(x: 0.95, y: 0.5))
        let effects = move(&r, -0.8, 0)
        XCTAssertEqual(r.state.area, .right)
        XCTAssertEqual(effects, [], "an edge ignores movement across it")
        _ = r.handle(.landed(CGPoint(x: 0.5, y: 0.5)))
        XCTAssertEqual(r.state.area, .right, "a second finger does not move the area")
    }

    func testVolumeIsRelativeAndNeverJumps() {
        var r = start(at: CGPoint(x: 0.95, y: 0.9))
        XCTAssertEqual(move(&r, 0, -0.02), [])
        let first = volumes(move(&r, 0, -0.015))
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(first[0], 0.4, accuracy: 0.02, "starts at the current level, not at the finger's height")
        XCTAssertEqual(r.state.phase, .adjusting)
        XCTAssertEqual(r.state.offset.x, 0)
        XCTAssertLessThan(r.state.offset.y, 0)
    }

    func testSixtyPercentOfAnEdgeIsTheFullRange() {
        var r = start(at: CGPoint(x: 0.95, y: 0.1), volume: 0)
        XCTAssertEqual(volumes(move(&r, 0, GestureTuning.lock - 0.001)).count, 0, "nothing moves inside the dead zone")
        XCTAssertEqual(volumes(move(&r, 0, 0.301))[0], 0.5, accuracy: 0.001)
        XCTAssertEqual(volumes(move(&r, 0, 0.35))[0], 1, accuracy: 0.001)
        var quick = start(at: CGPoint(x: 0.95, y: 0.1), volume: 0, sensitivity: 2)
        XCTAssertEqual(volumes(move(&quick, 0, GestureTuning.lock + 0.15))[0], 0.5, accuracy: 0.001)
        XCTAssertEqual(r.handle(.ended), [.adjusted(.volume)])
    }

    func testTouchPositionsAreUsedWhenKnown() {
        var r = start(at: CGPoint(x: 0.95, y: 0.2), volume: 0)
        let effects = r.handle(.moved(delta: .zero, touch: CGPoint(x: 0.95, y: 0.2 + GestureTuning.lock + 0.01)))
        XCTAssertEqual(volumes(effects)[0], 0.01 / GestureTuning.fullRange, accuracy: 0.001)
        // The delta says nothing moved; the reported position is what counts.
        XCTAssertEqual(volumes(r.handle(.moved(delta: .zero, touch: CGPoint(x: 0.95, y: 0.53))))[0], 0.5, accuracy: 0.001)
    }

    func testOutputWithoutSoftwareVolumeBlocks() {
        var r = start(at: CGPoint(x: 0.95, y: 0.5), volume: nil)
        r.volumeProblem = "No software volume."
        let effects = move(&r, 0, 0.2)
        XCTAssertEqual(effects, [.blocked(label: "Volume", reason: "No software volume.")])
        XCTAssertEqual(r.state.phase, .blocked(reason: "No software volume."))
        XCTAssertEqual(move(&r, 0, 0.2), [])
    }

    func testBrightnessMovesInStepsBothWays() {
        var r = start(at: CGPoint(x: 0.05, y: 0.3))
        let up = move(&r, 0, GestureTuning.lock + 0.001 + 0.1)
        XCTAssertEqual(up.filter { $0 == .stepBrightness(1) }.count, r.state.stepCount)
        XCTAssertGreaterThan(r.state.stepCount, 0)
        XCTAssertNil(r.state.value, "no percentage is claimed for brightness")
        let peak = r.state.stepCount
        let down = move(&r, 0, -0.1)
        XCTAssertEqual(down.filter { $0 == .stepBrightness(-1) }.count, peak - r.state.stepCount)
    }

    func testStepsHaveHysteresisAndReverse() {
        var r = start()
        XCTAssertEqual(performed(move(&r, 0.115, 0)), ["Next"])
        XCTAssertEqual(performed(move(&r, -0.03, 0)), [], "a small wobble back does nothing")
        XCTAssertEqual(performed(move(&r, 0.03, 0)), [], "and coming forward again does not repeat it")
        XCTAssertEqual(performed(move(&r, 0.11, 0)), ["Next"])
        XCTAssertEqual(r.state.stepCount, 2)
        XCTAssertEqual(performed(move(&r, -0.225, 0)), ["Previous", "Previous"], "moving back undoes")
        XCTAssertEqual(r.state.stepCount, 0)
        XCTAssertEqual(performed(move(&r, -0.115, 0)), ["Previous"])
        XCTAssertEqual(r.state.phase, .fired(.left, label: "Previous"))
        XCTAssertEqual(performed(r.handle(.ended)), [], "releasing adds nothing")
    }

    func testOneWayStepNeverFiresFromTheEmptySide() {
        var r = start(at: CGPoint(x: 0.5, y: 0.95))
        XCTAssertEqual(performed(move(&r, -0.4, 0)), [])
        XCTAssertEqual(performed(move(&r, 0.4, 0)), [], "coming back from the empty side fires nothing")
        XCTAssertEqual(performed(move(&r, 0.115, 0)), ["Only forward"])
    }

    func testReleaseArmsDisarmsAndFiresOnlyOnKeyRelease() {
        var r = start()
        XCTAssertEqual(performed(move(&r, 0, 0.1)), [])
        XCTAssertEqual(r.state.phase, .tracking(.up))
        let armed = move(&r, 0, 0.1)
        XCTAssertEqual(performed(armed), [])
        XCTAssertTrue(armed.contains { if case .armed = $0 { true } else { false } })
        XCTAssertEqual(r.state.phase, .armed(.up))
        XCTAssertEqual(performed(r.handle(.ended)), ["Up"])
        XCTAssertEqual(r.state.phase, .fired(.up, label: "Up"))
        XCTAssertEqual(r.handle(.ended), [], "nothing after the end")

        var back = start()
        _ = move(&back, 0, 0.2); _ = move(&back, 0, -0.18)
        XCTAssertEqual(back.state.phase, .tracking(.up))
        let effects = back.handle(.ended)
        XCTAssertEqual(performed(effects), [])
        XCTAssertEqual(effects, [.dropped(label: "Up", reason: "You moved back to the middle before releasing the key.")])
    }

    func testConfirmNeedsAClickAndReleaseCancels() {
        var r = start()
        _ = move(&r, 0, -0.2)
        XCTAssertEqual(r.state.phase, .needsConfirm(.down))
        XCTAssertEqual(performed(r.handle(.click)), ["Down"])
        XCTAssertEqual(performed(r.handle(.click)), [], "one confirm, one run")
        XCTAssertEqual(performed(move(&r, 0, 0.5)), [])
        XCTAssertEqual(performed(r.handle(.ended)), [])

        var unconfirmed = start()
        _ = move(&unconfirmed, 0, -0.2)
        let effects = unconfirmed.handle(.ended)
        XCTAssertEqual(performed(effects), [])
        XCTAssertEqual(effects, [.dropped(label: "Down", reason: "You released the key without clicking, so it did not run.")])
    }

    func testClickRunsOnlyBeforeMovement() {
        var r = start()
        XCTAssertEqual(performed(r.handle(.click)), ["Click"])
        var moving = start()
        _ = move(&moving, 0, 0.2)
        XCTAssertEqual(performed(moving.handle(.click)), [], "a click while a release action is armed does nothing")
        var tracking = start()
        _ = move(&tracking, 0, 0.08)
        XCTAssertEqual(performed(tracking.handle(.click)), [])
    }

    func testCancelFiresNothing() {
        for reason in [CancelReason.otherKey, .appChanged, .captureLost, .timeout] {
            var r = start()
            _ = move(&r, 0, 0.2)
            XCTAssertEqual(r.handle(.cancelled(reason)), [.cancelled(reason, label: "Up")])
            XCTAssertEqual(r.handle(.ended), [])
            XCTAssertEqual(r.handle(.click), [])
            XCTAssertEqual(r.state.phase, reason == .otherKey ? .ready : .blocked(reason: reason.explanation))
        }
        var idle = start()
        XCTAssertEqual(idle.handle(.cancelled(.otherKey)), [], "Fn plus an arrow key leaves no trace")
        var stepped = start()
        _ = move(&stepped, 0.12, 0)
        XCTAssertEqual(stepped.handle(.cancelled(.appChanged)), [], "what already ran is not reported as dropped")
    }

    func testNoiseDoesNothing() {
        for spot in [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.95, y: 0.5), CGPoint(x: 0.05, y: 0.5), CGPoint(x: 0.5, y: 0.95)] {
            var r = start(at: spot)
            var effects: [GestureEffect] = []
            for i in 0..<200 { effects += move(&r, i % 2 == 0 ? 0.012 : -0.012, i % 4 < 2 ? 0.012 : -0.012) }
            XCTAssertEqual(effects, [])
            XCTAssertEqual(r.state.phase, .ready)
            XCTAssertEqual(r.handle(.ended), [])
        }
        var bad = start()
        XCTAssertEqual(move(&bad, .nan, .infinity), [])
    }

    func testCentreLocksToOneAxis() {
        var r = start()
        _ = move(&r, 0.01, 0.06)
        XCTAssertEqual(r.state.phase, .tracking(.up))
        XCTAssertEqual(performed(move(&r, 0.5, 0)), [], "sideways travel after the lock is ignored")
        XCTAssertEqual(r.state.offset.x, 0)
        XCTAssertLessThanOrEqual(abs(r.state.offset.y), 1)
    }

    func testLeftHandedSwapsSideEdgesOnly() {
        var r = start(at: CGPoint(x: 0.05, y: 0.2), volume: 0.2, leftHanded: true)
        XCTAssertEqual(r.state.area, .left)
        XCTAssertFalse(volumes(move(&r, 0, 0.3)).isEmpty, "volume moved to the left edge")
        XCTAssertEqual(r.profile.edges.right, .continuous(.brightness))
        XCTAssertEqual(r.profile.edges.top, profile.edges.top)
        var centre = start(leftHanded: true)
        XCTAssertEqual(performed(move(&centre, 0.115, 0)), ["Next"], "next stays to the right")
    }

    func testLiftingStartsOverWithoutFiring() {
        var r = start(at: CGPoint(x: 0.95, y: 0.5))
        _ = r.handle(.lifted)
        _ = r.handle(.landed(CGPoint(x: 0.5, y: 0.5)))
        XCTAssertEqual(r.state.area, .centre)
        XCTAssertEqual(performed(move(&r, 0.115, 0)), ["Next"])
    }

    func testSameInputSameOutput() {
        func play() -> ([GestureEffect], FieldState) {
            var r = start(at: CGPoint(x: 0.5, y: 0.5))
            var effects: [GestureEffect] = []
            for i in 0..<60 { effects += move(&r, i < 30 ? 0.01 : -0.012, 0.001) }
            effects += r.handle(.ended)
            return (effects, r.state)
        }
        XCTAssertEqual(play().0, play().0)
        XCTAssertEqual(play().1, play().1)
    }
}
