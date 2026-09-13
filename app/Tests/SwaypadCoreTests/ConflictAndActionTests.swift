import AppKit
import XCTest
@testable import SwaypadCore

final class ConflictTests: XCTestCase {
    private func ids(_ c: [Conflict]) -> Set<String> { Set(c.map(\.id)) }

    func testGlobeAndActivationKey() {
        var s = SystemSnapshot()
        s.hasAccessibility = true
        s.globeAction = 0
        XCTAssertEqual(ConflictDetector.system(s, key: .globe), [])
        for value in [1, 2, 3, nil] as [Int?] {
            s.globeAction = value
            XCTAssertEqual(ids(ConflictDetector.system(s, key: .globe)), ["globe"])
            XCTAssertEqual(ConflictDetector.system(s, key: .rightOption), [])
        }
        s.hasAccessibility = false
        XCTAssertEqual(ConflictDetector.system(s, key: .rightOption), [], "a held modifier needs no permission")
        XCTAssertEqual(ConflictDetector.system(s, key: .hotKey), [], "the hot key needs no permission")
    }

    func testSystemShortcutsAndGestures() {
        var s = SystemSnapshot()
        s.hasAccessibility = true
        s.shortcuts = [SystemShortcut(keyCode: 49, modifiers: 0x1800)] // ⌃⌥Space
        XCTAssertEqual(ids(ConflictDetector.system(s, key: .hotKey)), ["hotkey"])
        s.shortcuts = []
        s.rightEdgeSwipe = true; s.threeFingerDrag = true; s.controlScrollZoom = true
        s.runningBundleIDs = ["com.hegenberg.BetterTouchTool", "com.seewillow.WillowMac", "com.apple.finder"]
        let found = ConflictDetector.system(s, key: .controlOption)
        XCTAssertEqual(ids(found), ["edge-swipe", "three-finger", "zoom", "app.com.hegenberg.BetterTouchTool", "app.com.seewillow.WillowMac"])
        XCTAssertTrue(found.filter { $0.id.hasPrefix("app.") }.allSatisfy { $0.severity == .info })
    }

    func testProfileProblems() {
        var s = SystemSnapshot()
        let safari = BuiltInProfiles.all.first { $0.id == "safari" }!
        XCTAssertEqual(ids(ConflictDetector.profile(safari, among: BuiltInProfiles.all, s)), ["access"])
        s.hasAccessibility = true
        XCTAssertEqual(ConflictDetector.profile(safari, among: BuiltInProfiles.all, s), [])

        let copy = Profile(id: "copy", name: "Copy", mode: .custom, bundleIDs: ["com.apple.Safari"],
                           centre: Field(vertical: .pair(negative: control("Spot", .release, .keystroke(KeyStroke("⌘Space", keyCode: 49, command: true))),
                                                         positive: control("Blank", .release, .shortcut(name: "  ")))),
                           click: control("Steps", .release, .sequence([])))
        s.shortcuts = [SystemShortcut(keyCode: 49, modifiers: 0x100)] // ⌘Space
        XCTAssertEqual(ids(ConflictDetector.profile(copy, among: BuiltInProfiles.all + [copy], s)), ["claim.safari", "system.v-", "incomplete.v+", "incomplete.click"])
        let empty = Profile(id: "e", name: "Empty", mode: .custom, bundleIDs: [], centre: Field())
        XCTAssertEqual(ids(ConflictDetector.profile(empty, among: [empty], s)), ["empty"])
        for p in BuiltInProfiles.all { XCTAssertFalse(ConflictDetector.profile(p, among: BuiltInProfiles.all, SystemSnapshot()).contains { $0.id.hasPrefix("incomplete") || $0.id.hasPrefix("claim") }, p.name) }
    }
}

@MainActor
final class ActionTests: XCTestCase {
    func testMenuItemsMatchByCharacterOrVirtualKey() {
        func item(_ c: String?, _ modifiers: Int, key: Int? = nil) -> MenuVerifier.Item { .init(character: c, virtualKey: key, modifiers: modifiers, enabled: true) }
        let back = KeyStroke("⌘[", keyCode: 33, command: true)
        XCTAssertTrue(MenuVerifier.matches(item("[", 0), back, keyCode: 33))
        XCTAssertFalse(MenuVerifier.matches(item("[", 1), back, keyCode: 33))
        XCTAssertFalse(MenuVerifier.matches(item("]", 0), back, keyCode: 33))
        let reopen = KeyStroke("⇧⌘T", keyCode: 17, command: true, shift: true)
        XCTAssertTrue(MenuVerifier.matches(item("T", 1), reopen, keyCode: 17))
        let arrow = KeyStroke("⌥⌘←", keyCode: 123, command: true, option: true)
        XCTAssertTrue(MenuVerifier.matches(item(nil, 2, key: 123), arrow, keyCode: 123))
        XCTAssertFalse(MenuVerifier.matches(item(nil, 2, key: 124), arrow, keyCode: 123))
        XCTAssertTrue(MenuVerifier.matches(item(nil, 8, key: 100), KeyStroke("F8", keyCode: 100), keyCode: 100))
        XCTAssertTrue(MenuVerifier.matches(item("+", 0), KeyStroke("⌘+", keyCode: 24, command: true), keyCode: 24))
    }

    func testCharacterShortcutsResolveOnTheCurrentLayout() {
        let t = KeystrokeSender.resolve(KeyStroke("⌘T", keyCode: 0, command: true))
        XCTAssertEqual(KeystrokeSender.resolve(KeyStroke("⌘T", keyCode: t, command: true)), t)
        XCTAssertEqual(KeystrokeSender.resolve(KeyStroke("⌃⇥", keyCode: 48, control: true)), 48)
        XCTAssertEqual(KeystrokeSender.resolve(KeyStroke("F8", keyCode: 100)), 100)
        XCTAssertEqual(KeystrokeSender.resolve(KeyStroke("←", keyCode: 123)), 123)
    }

    func testWindowGeometry() {
        let visible = CGRect(x: 0, y: 25, width: 1441, height: 875)
        let size = CGSize(width: 600, height: 2000)
        XCTAssertEqual(WindowPlacer.frame(.left, window: size, visible: visible), CGRect(x: 0, y: 25, width: 720, height: 875))
        XCTAssertEqual(WindowPlacer.frame(.right, window: size, visible: visible), CGRect(x: 721, y: 25, width: 720, height: 875))
        XCTAssertEqual(WindowPlacer.frame(.maximize, window: size, visible: visible), visible)
        XCTAssertEqual(WindowPlacer.frame(.center, window: size, visible: visible), CGRect(x: 421, y: 25, width: 600, height: 875))
    }

    func testOnlyWebAndAppLinks() {
        for good in ["https://example.com/a?b=1", "http://localhost:3000", "things:///add?title=x", "shortcuts://run-shortcut?name=a", "mailto:a@b.c"] {
            guard case .success = LinkPolicy.url(good) else { return XCTFail(good) }
        }
        for bad in ["", "example.com", "file:///etc/passwd", "javascript:alert(1)", "data:text/html,x", "ssh://host", "SMB://x", "https://", "C:\\x"] {
            guard case .failure = LinkPolicy.url(bad) else { return XCTFail(bad) }
        }
    }

    func testClipboardIsPutBackWhole() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem()
        item.setString("plain", forType: .string)
        item.setData(Data([1, 2, 3]), forType: NSPasteboard.PasteboardType("app.swaypad.test"))
        let second = NSPasteboardItem()
        second.setString("<b>x</b>", forType: .html)
        board.clearContents(); board.writeObjects([item, second])
        let saved = PasteboardSnapshot(board)
        board.clearContents(); board.setString("selection", forType: .string)
        saved.restore(to: board)
        XCTAssertEqual(board.pasteboardItems?.count, 2)
        XCTAssertEqual(board.string(forType: .string), "plain")
        XCTAssertEqual(board.pasteboardItems?[0].data(forType: .init("app.swaypad.test")), Data([1, 2, 3]))
        XCTAssertEqual(board.pasteboardItems?[1].string(forType: .html), "<b>x</b>")
    }

    func testSavedCommandReportsExitStatusAndKeepsOutputPrivate() async {
        let home = temporaryHome(self)
        let actions = SystemActions(paths: EnginePaths(home: home, helper: home))
        let app = FrontApp(name: "Test", bundleID: nil, pid: -1)
        let ok = await actions.perform(control("Test", .confirm, .shell(name: "../x y", command: "echo SECRET-OUTPUT", directory: home.path)), in: app)
        XCTAssertTrue(ok.succeeded, ok.message)
        XCTAssertFalse(ok.message.contains("SECRET"))
        let log = home.appendingPathComponent("Library/Application Support/Swaypad/logs/---x-y.log")
        XCTAssertTrue((try? String(contentsOf: log, encoding: .utf8))?.contains("SECRET-OUTPUT") == true)
        XCTAssertEqual(permissions(log), 0o600)
        let bad = await actions.perform(control("Test", .confirm, .shell(name: "n", command: "exit 3", directory: home.path)), in: app)
        XCTAssertFalse(bad.succeeded)
        XCTAssertTrue(bad.message.contains("exit 3"), bad.message)
        let gone = await actions.perform(control("Test", .confirm, .shell(name: "n", command: "true", directory: "/nonexistent-folder")), in: app)
        XCTAssertFalse(gone.succeeded)
    }
}
