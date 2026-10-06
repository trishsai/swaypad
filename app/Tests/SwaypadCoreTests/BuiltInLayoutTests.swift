import XCTest
@testable import SwaypadCore

final class BuiltInLayoutTests: XCTestCase {
    private func url() -> URL { temporaryHome(self).appendingPathComponent("support/profiles.json") }
    private func builtIn(_ id: String) -> Profile { BuiltInProfiles.all.first { $0.id == id }! }
    /// Writes a saved file as it would be on disk, without going through `save`.
    private func saved(_ profiles: [Profile], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(ProfileDocument(profiles: profiles)).write(to: url)
    }
    private func keys(_ action: Action) -> [KeyStroke] {
        switch action {
        case .keystroke(let k): [k]
        case .sequence(let steps): steps.flatMap(keys)
        default: []
        }
    }
    private func keys(_ p: Profile) -> [KeyStroke] { p.controls.flatMap { keys($0.control.action) } }

    func testEachAppHasItsOwnLayoutAndTheAgentLayerHasNone() {
        let store = ProfileStore(url: url())
        XCTAssertEqual(store.profile(for: "com.t3tools.t3code").id, "t3code")
        XCTAssertEqual(store.profile(for: "com.anthropic.claudefordesktop").id, "claude")
        XCTAssertEqual(store.profile(for: "dev.warp.Warp-Stable").id, "warp")
        XCTAssertEqual(store.agentLayer.id, BuiltInProfiles.agentsID)
        XCTAssertTrue(store.agentLayer.bundleIDs.isEmpty)
        XCTAssertEqual(Set(BuiltInProfiles.all.map(\.id)).count, BuiltInProfiles.all.count)
        let claimed = BuiltInProfiles.all.flatMap(\.bundleIDs)
        XCTAssertEqual(Set(claimed).count, claimed.count, "no two built-ins ship for one app")
        for p in BuiltInProfiles.all { XCTAssertEqual(p.edges.right, .continuous(.volume), p.name) }
    }

    func testNoBuiltInPressesShiftTabOrReturn() {
        for p in BuiltInProfiles.all {
            for k in keys(p) {
                XCTAssertFalse([36, 76].contains(k.keyCode), "\(p.name): \(k.display) is Return")
                XCTAssertFalse(k.keyCode == 48 && k.shift && !k.command && !k.control && !k.option, "\(p.name): Shift+Tab")
            }
        }
    }

    func testClaudeCodeLayoutsCannotApproveAnything() {
        for choice in BuiltInProfiles.terminalChoices {
            let p = builtIn(choice.claudeCode)
            XCTAssertTrue(p.bundleIDs.isEmpty, "off until the user turns it on")
            // Not even Control+Tab, which a terminal with one tab might pass on as Tab or Shift+Tab.
            XCTAssertFalse(keys(p).contains { [36, 48, 76].contains($0.keyCode) }, p.name)
            for (_, c) in p.controls {
                switch c.action {
                case .keystroke, .menu: break
                default: XCTFail("\(p.name): \(c.label) does more than press a key or a menu command")
                }
            }
            let escapes = p.controls.filter { keys($0.control.action).contains { $0.keyCode == 53 } }
            XCTAssertEqual(escapes.map(\.control.label), ["Interrupt Claude"], p.name)
            XCTAssertEqual(escapes.first?.control.commit, .confirm, p.name)
        }
    }

    func testT3CodeLeavesOutWhatItsTerminalReadsDifferently() {
        // With the terminal focused, ⌘K clears it and ⌘D splits it.
        let used = keys(builtIn("t3code")).map(\.display)
        XCTAssertFalse(used.contains("⌘K"))
        XCTAssertFalse(used.contains("⌘D"))
        XCTAssertFalse(used.contains("⌘W"))
    }

    func testAFileFromAnEarlierVersionStillLoads() throws {
        let url = url()
        var oldAgents = builtIn(BuiltInProfiles.agentsID)
        oldAgents.bundleIDs = ["com.t3tools.t3code"]
        oldAgents.sensitivity = 1.5
        var safari = builtIn("safari")
        safari.sensitivity = 2
        try saved([oldAgents, safari], to: url)

        var store = ProfileStore(url: url)
        XCTAssertNil(store.notice)
        XCTAssertEqual(store.profile(for: "com.t3tools.t3code").id, "t3code", "new built-ins reach someone with a file")
        XCTAssertEqual(store.agentLayer.sensitivity, 1.5, "their changes to the agent layer are kept")
        XCTAssertTrue(store.agentLayer.bundleIDs.isEmpty)
        XCTAssertEqual(store.profile(for: "com.apple.Safari").sensitivity, 2)
        XCTAssertFalse(ConflictDetector.profile(builtIn("t3code"), among: store.profiles, SystemSnapshot()).contains { $0.id.hasPrefix("claim") })

        store.save(store.agentLayer)
        XCTAssertEqual(ProfileStore(url: url).profiles, store.profiles)
    }

    func testAnOwnLayoutUnderANameABuiltInTookStaysTheirs() throws {
        let url = url()
        let mine = Profile(id: "warp", name: "Mine", mode: .custom, bundleIDs: ["com.example.app"], centre: Field(), click: control("Go"))
        var edited = builtIn("claude")
        edited.sensitivity = 2
        try saved([mine, edited], to: url)

        let store = ProfileStore(url: url)
        XCTAssertEqual(store.profile(for: "com.example.app").name, "Mine")
        XCTAssertFalse(store.profile(for: "com.example.app").isBuiltIn)
        XCTAssertEqual(store.profile(for: "dev.warp.Warp-Stable").id, "warp")
        XCTAssertEqual(store.profile(for: "com.anthropic.claudefordesktop").sensitivity, 2, "an edited built-in is still that built-in")
    }

    func testClaudeCodeKeysAreSwitchedOnAndOffPerTerminal() throws {
        let url = url()
        var store = ProfileStore(url: url)
        func layout(_ id: String) -> Profile { store.profiles.first { $0.id == id }! }
        for choice in BuiltInProfiles.terminalChoices {
            let app = choice.terminal.bundleIDs[0]
            XCTAssertEqual(store.profile(for: app).id, choice.terminal.id)
            XCTAssertFalse(choice.usesClaudeCode(store.profiles))

            store.save(choice.switching(layout(choice.claudeCode), on: true))
            XCTAssertTrue(choice.usesClaudeCode(store.profiles))
            XCTAssertEqual(ProfileStore(url: url).profile(for: app).id, choice.claudeCode, "kept after a restart")
            for p in [layout(choice.terminal.id), layout(choice.claudeCode)] {
                XCTAssertFalse(ConflictDetector.profile(p, among: store.profiles, SystemSnapshot()).contains { $0.id.hasPrefix("claim") }, p.name)
            }
            for other in BuiltInProfiles.terminalChoices where other.terminal.id != choice.terminal.id {
                XCTAssertEqual(store.profile(for: other.terminal.bundleIDs[0]).id, other.terminal.id, "one terminal at a time")
            }

            store.save(choice.switching(layout(choice.claudeCode), on: false))
            XCTAssertEqual(store.profile(for: app).id, choice.terminal.id)
        }
        XCTAssertNil(ProfileStore(url: url).notice, "undoing the last change does not leave a file that reads as damaged")
        XCTAssertFalse(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("claude-code"), "an untouched layout is not left in the file")
    }

    func testSwitchingKeepsEditsAndAnOwnTerminalProfileStillWins() {
        var store = ProfileStore(url: url())
        let choice = BuiltInProfiles.terminalChoices[0]
        var p = store.profiles.first { $0.id == choice.claudeCode }!
        p.sensitivity = 2
        store.save(choice.switching(p, on: true))
        p = store.profiles.first { $0.id == choice.claudeCode }!
        store.save(choice.switching(p, on: false))
        XCTAssertEqual(store.profiles.first { $0.id == choice.claudeCode }?.sensitivity, 2)
        XCTAssertEqual(store.profile(for: "com.apple.Terminal").id, "terminal")

        store.save(choice.switching(store.profiles.first { $0.id == choice.claudeCode }!, on: true))
        store.save(Profile(id: "mine", name: "Mine", mode: .custom, bundleIDs: ["com.apple.Terminal"], centre: Field()))
        XCTAssertEqual(store.profile(for: "com.apple.Terminal").id, "mine")
    }
}
