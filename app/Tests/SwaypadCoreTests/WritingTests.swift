import XCTest
@testable import SwaypadCore

/// The Writing layout: an insertion point moved like a slide along a space bar.
final class WritingTests: XCTestCase {
    private let writing = BuiltInProfiles.all.first { $0.id == "writing" }!

    private func landed(_ profile: Profile? = nil, at p: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> GestureRecognizer {
        var r = GestureRecognizer(profile: profile ?? writing)
        _ = r.handle(.landed(p))
        return r
    }
    private func move(_ r: inout GestureRecognizer, _ x: Double, _ y: Double) -> [String] {
        r.handle(.moved(delta: CGPoint(x: x, y: y), touch: nil)).compactMap { if case .perform(let c) = $0 { c.label } else { nil } }
    }

    func testCharactersAndLinesInOneSlide() {
        var r = landed()
        XCTAssertEqual(move(&r, 0.02, 0), [], "less than a character")
        XCTAssertEqual(move(&r, 0.015, 0), ["Right"])
        XCTAssertEqual(move(&r, 0.09, 0), ["Right", "Right", "Right"])
        XCTAssertEqual(move(&r, 0, 0.09), ["Line up"], "up without lifting")
        XCTAssertEqual(move(&r, 0, -0.17), ["Line down", "Line down"])
        XCTAssertEqual(move(&r, -0.07, 0), ["Left", "Left"])
        XCTAssertEqual(r.handle(.click), [], "a click with the finger moving is an accident")
        XCTAssertEqual(r.handle(.ended), [], "nothing more on release")
    }

    func testADiagonalDoesNotZigZag() {
        var r = landed()
        var found: [String] = []
        for _ in 0..<20 { found += move(&r, 0.012, 0.015) }
        XCTAssertEqual(Set(found).count, 1, "\(found)")
        var across = landed()
        _ = move(&across, 0.04, 0)
        XCTAssertEqual(move(&across, 0.01, 0.05), [], "not clearly the other way yet")
    }

    func testAWobbleDoesNothingAndReversingNeedsAWholeStep() {
        var r = landed()
        for _ in 0..<10 { XCTAssertEqual(move(&r, 0.02, 0.01) + move(&r, -0.02, -0.01), []) }
        XCTAssertEqual(move(&r, 0.031, 0), ["Right"])
        XCTAssertEqual(move(&r, -0.02, 0), [])
        XCTAssertEqual(move(&r, -0.02, 0), ["Left"])
    }

    func testWithoutFreeTheMiddleKeepsToOneAxis() {
        var locked = writing
        locked.centre.free = nil
        var r = landed(locked)
        XCTAssertFalse(move(&r, 0.12, 0).isEmpty)
        XCTAssertEqual(move(&r, 0, 0.4), [])
    }

    func testTheEdgesGoByWordSelectAndUndo() {
        for (start, delta, label) in [(CGPoint(x: 0.5, y: 0.95), CGPoint(x: -0.12, y: 0), "Previous word"),
                                      (CGPoint(x: 0.5, y: 0.05), CGPoint(x: 0.12, y: 0), "Select right"),
                                      (CGPoint(x: 0.05, y: 0.5), CGPoint(x: 0, y: -0.12), "Undo"),
                                      (CGPoint(x: 0.05, y: 0.5), CGPoint(x: 0, y: 0.12), "Redo")] {
            var r = landed(at: start)
            XCTAssertEqual(move(&r, delta.x, delta.y), [label])
        }
        guard case .continuous(.volume)? = writing.edges.right else { return XCTFail("the right edge is volume, as everywhere") }
    }

    func testAKeptFileWithItsOwnWritingLayoutIsLeftAlone() throws {
        let url = temporaryHome(self).appendingPathComponent("profiles.json")
        let mine = Profile(id: "writing", name: "Mine", mode: .custom, bundleIDs: ["com.example.editor"], centre: Field())
        try JSONEncoder().encode(ProfileDocument(profiles: [mine])).write(to: url)
        let store = ProfileStore(url: url)
        XCTAssertEqual(store.profile(for: "com.example.editor").name, "Mine")
        XCTAssertEqual(store.profile(for: "com.apple.TextEdit").id, "writing")
    }

    /// A right Option held down is a modifier on the real keyboard. Nothing Swaypad makes carries it.
    @MainActor
    func testMadeKeyPressesCarryOnlyTheirOwnModifiers() throws {
        let cases: [(KeyStroke, CGEventFlags)] = [(KeyStroke("←", keyCode: 123), []),
                                                  (KeyStroke("↑", keyCode: 126), []),
                                                  (KeyStroke("⌥←", keyCode: 123, option: true), .maskAlternate),
                                                  (KeyStroke("⇧⌥→", keyCode: 124, shift: true, option: true), [.maskShift, .maskAlternate]),
                                                  (KeyStroke("⌘Z", keyCode: 6, command: true), .maskCommand)]
        for (stroke, flags) in cases {
            let events = try XCTUnwrap(KeystrokeSender.events(for: stroke, code: stroke.keyCode))
            XCTAssertEqual(events.map(\.type), [.keyDown, .keyUp])
            for event in events {
                XCTAssertEqual(event.flags, flags, stroke.display)
                XCTAssertEqual(event.flags.rawValue & 0x60, 0, "neither Option key's own bit")
                XCTAssertEqual(event.getIntegerValueField(.eventSourceUserData), KeystrokeSender.marker)
                XCTAssertNotEqual(event.getIntegerValueField(.eventSourceStateID), Int64(CGEventSourceStateID.hidSystemState.rawValue))
                XCTAssertNotEqual(event.getIntegerValueField(.eventSourceStateID), Int64(CGEventSourceStateID.combinedSessionState.rawValue))
            }
        }
    }
}
