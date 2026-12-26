import XCTest
@testable import SwaypadCore

/// Snippets and opening apps. Nothing here types or opens anything.
@MainActor
final class NewActionTests: XCTestCase {
    private var posted: [CGEvent] = []
    private var front: pid_t? = 10
    private var secure = false, trusted = true
    private var onPause: () -> Void = {}
    private let app = FrontApp(name: "Notes", bundleID: "com.apple.Notes", pid: 10)

    private func typer() -> TextTyper {
        var host = TextTyper.Host()
        host.isTrusted = { self.trusted }
        host.isSecure = { self.secure }
        host.frontPID = { self.front }
        host.post = { self.posted.append($0) }
        host.pause = { self.onPause() }
        return TextTyper(host: host)
    }

    private var typed: String {
        posted.filter { $0.type == .keyDown }.map { event in
            var length = 0
            var units = [UniChar](repeating: 0, count: 64)
            event.keyboardGetUnicodeString(maxStringLength: units.count, actualStringLength: &length, unicodeString: &units)
            return String(utf16CodeUnits: units, count: length)
        }.joined()
    }

    func testLimitsAndWhatASnippetMayHold() {
        XCTAssertNil(Snippet.problem(String(repeating: "a", count: 2000)))
        XCTAssertNotNil(Snippet.problem(String(repeating: "a", count: 2001)))
        XCTAssertNotNil(Snippet.problem(""))
        XCTAssertNotNil(Snippet.problem(String(repeating: "👨‍👩‍👧‍👦", count: 1000)), "too long on the wire")
        XCTAssertNil(Snippet.problem("Two lines\n\tand a tab, café, 👩🏽‍💻, 🏴󠁧󠁢󠁳󠁣󠁴󠁿"))
        for hidden in ["\u{1B}[A", "a\u{7F}", "a\rb", "a\u{202E}b", "a\u{2066}b", "a\u{200B}b", "\u{F700}", "a\u{2028}b"] {
            XCTAssertNotNil(Snippet.problem(hidden), hidden.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " "))
        }
        XCTAssertEqual(Snippet.cleaned("a\r\nb\u{202E}\u{1B}c\rd"), "a\nbc\nd")
        XCTAssertNil(Snippet.problem(Snippet.cleaned(String(repeating: "👨‍👩‍👧‍👦", count: 3000))))
    }

    func testPiecesNeverSplitACharacter() {
        let text = String(repeating: "ab👩🏽‍💻", count: 30) + "e" + String(repeating: "\u{301}", count: 40) + "end"
        let chunks = TextTyper.chunks(text)
        XCTAssertEqual(chunks.flatMap(\.units), Array(text.utf16))
        XCTAssertEqual(chunks.map(\.characters).reduce(0, +), text.count)
        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.units.count, TextTyper.chunkUnits)
            XCTAssertFalse(UTF16.isTrailSurrogate(chunk.units.first!))
            XCTAssertFalse(UTF16.isLeadSurrogate(chunk.units.last!))
        }
    }

    func testTypingSendsTheTextWithNoModifiersAndSaysOnlyHowLongItWas() async {
        let text = "Kind regards,\nSam Example, Lighthouse"
        let result = await typer().type(text, to: app)
        XCTAssertEqual(result, .ok("Typed \(text.count) characters."))
        XCTAssertEqual(typed, text)
        for event in posted {
            XCTAssertEqual(event.flags, [])
            XCTAssertEqual(event.getIntegerValueField(.keyboardEventKeycode), 0, "no Return key, ever")
            XCTAssertEqual(event.getIntegerValueField(.eventSourceUserData), KeystrokeSender.marker)
        }
    }

    func testSecureInputAndAnotherAppStopIt() async {
        secure = true
        var result = await typer().type("secret", to: app)
        XCTAssertEqual(result, .failed(TextTyper.secureInput))
        XCTAssertTrue(posted.isEmpty)
        secure = false
        front = 11
        result = await typer().type("hello", to: app)
        XCTAssertEqual(result, .failed("Nothing was typed because Notes is no longer in front."))
        XCTAssertTrue(posted.isEmpty)
        front = 10
        onPause = { self.secure = true }
        let long = String(repeating: "x", count: 100)
        result = await typer().type(long, to: app)
        XCTAssertEqual(result, .failed("Typed 20 of 100 characters, then stopped because secure input came on, usually for a password field."))
        XCTAssertEqual(typed.count, 20)
    }

    func testStoppingSwaypadEndsTheSnippet() async {
        let typer = typer()
        onPause = { typer.stop() }
        let result = await typer.type(String(repeating: "x", count: 100), to: app)
        XCTAssertFalse(result.succeeded)
        XCTAssertEqual(typed.count, 20)
    }

    private func actions() -> SystemActions {
        let home = temporaryHome(self)
        return SystemActions(paths: EnginePaths(home: home, helper: home), typer: typer(), runner: FakeRunner(), pasteboard: NSPasteboard.withUniqueName())
    }

    func testOpeningAnAppNeedsItToBeThere() async {
        let actions = actions()
        var opened: [URL] = []
        actions.launch = { opened.append($0) }
        actions.locateApp = { $0 == "com.apple.iCal" ? URL(fileURLWithPath: "/System/Applications/Calendar.app") : nil }
        let calendar = control("Calendar", .release, .openApp(bundleID: "com.apple.iCal", name: "Calendar"))
        let gone = control("Gone", .release, .openApp(bundleID: "com.example.gone", name: "Gone"))
        var reason = await actions.check(calendar, in: app)
        XCTAssertNil(reason)
        var result = await actions.perform(calendar, in: app)
        XCTAssertEqual(result, .ok("Opened Calendar."))
        XCTAssertEqual(opened.map(\.lastPathComponent), ["Calendar.app"])
        let missing = "Gone isn’t installed on this Mac, or it has moved. Choose the app again in Controls."
        reason = await actions.check(gone, in: app)
        XCTAssertEqual(reason, missing)
        result = await actions.perform(gone, in: app)
        XCTAssertEqual(result, .failed(missing))
        XCTAssertEqual(opened.count, 1)
        XCTAssertFalse(Action.openApp(bundleID: "a", name: "A").needsAccessibility)
        XCTAssertTrue(Action.text("a").needsAccessibility)
    }

    func testASnippetsRecordNeverHoldsItsWords() async {
        let home = temporaryHome(self)
        let paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        let input = ScriptedInputSource()
        let real = SystemActions(paths: paths, typer: typer(), runner: FakeRunner(), pasteboard: NSPasteboard.withUniqueName())
        let engine = LiveEngine(input: input, paths: paths, defaults: defaults, volume: FakeVolume(), actions: real,
                                system: FakeSystem(), runner: FakeRunner(), tools: AgentTools(), emergencyKey: false)
        engine.start()
        var ring = engine.ring
        ring[0] = control("Sign off", .release, .text("zebra crossing"))
        engine.save(ring)
        input.send(.began(shift: false), .command(true), .landed(.zero), .moved(delta: CGPoint(x: 0, y: 0.2), touch: nil), .ended)
        await engine.waitUntilIdle()
        XCTAssertEqual(typed, "zebra crossing")
        XCTAssertEqual(engine.records.first?.explanation, "Typed 14 characters.")
        XCTAssertFalse(engine.records.contains { $0.explanation.contains("zebra") || $0.label.contains("zebra") })
    }
}
