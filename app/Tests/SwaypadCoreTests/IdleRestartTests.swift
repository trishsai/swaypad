import XCTest
@testable import SwaypadCore

final class IdleRestartTests: XCTestCase {
    func testWaitsForBothTheClosedWindowAndTheLastHold() {
        XCTAssertEqual(IdleRestart.wait(closedFor: 0, sinceHold: 500), 60)
        XCTAssertEqual(IdleRestart.wait(closedFor: 100, sinceHold: 45), 15)
        XCTAssertEqual(IdleRestart.wait(closedFor: 61, sinceHold: 90), 0)
    }

    /// A shell stands in for the new copy.
    private func child(_ script: String) throws -> Successor {
        try XCTUnwrap(Successor(executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", script]))
    }

    func testHandsOverThroughThePipe() throws {
        let file = temporaryHome(self).appendingPathComponent("received")
        let next = try child("echo noise; echo 'swaypad-ready 1'; cat > '\(file.path)'")
        XCTAssertEqual(next.ready(), true)
        let record = GestureRecord(profileName: "Safari", appName: "Safari", label: "Back", outcome: .fired, explanation: "Sent ⌘[.")
        XCTAssertTrue(next.takeOver(Handover(records: [record], selectedSessionID: "abc", heardFrom: [.codex], pane: "Agents")))
        waitpid(next.pid, nil, 0)
        let copy = try FileHandle(forReadingFrom: file)
        let received = try XCTUnwrap(IdleRestart.inherit(from: copy.fileDescriptor, parentGone: { true }))
        XCTAssertEqual(received.records, [record])
        XCTAssertEqual(received.selectedSessionID, "abc")
        XCTAssertEqual(received.heardFrom, [.codex])
        XCTAssertEqual(received.pane, "Agents")
    }

    func testAnUntrustedCopySaysSo() throws {
        let next = try child("echo 'swaypad-ready 0'; sleep 5")
        XCTAssertEqual(next.ready(), false)
        next.abandon()
    }

    func testASilentOrDeadCopyIsNotWaitedFor() throws {
        let silent = try child("sleep 30")
        let began = Date()
        XCTAssertNil(silent.ready(within: 0.3))
        XCTAssertLessThan(Date().timeIntervalSince(began), 2)
        silent.abandon()
        XCTAssertNotEqual(kill(silent.pid, 0), 0, "ended and reaped")
        let dead = try child("exit 3")
        XCTAssertNil(dead.ready(within: 3))
        _ = dead.takeOver(Handover()) // writing to a copy that has gone must not end this process
        dead.abandon()
    }

    func testWithoutAHandoverTheNewCopyLeaves() {
        var fds: [Int32] = [0, 0]
        XCTAssertEqual(pipe(&fds), 0)
        close(fds[1]) // the old copy died
        XCTAssertNil(IdleRestart.inherit(from: fds[0], parentGone: { true }))
        close(fds[0])
        XCTAssertEqual(pipe(&fds), 0)
        XCTAssertNil(IdleRestart.inherit(from: fds[0], timeout: 0.2, parentGone: { true }), "the old copy hung")
        _ = "half".withCString { write(fds[1], $0, 4) }
        close(fds[1])
        XCTAssertNil(IdleRestart.inherit(from: fds[0], parentGone: { true }), "a cut off handover is not used")
        close(fds[0])
    }
}
