import XCTest
@testable import SwaypadCore
@testable import SwaypadModel

/// The ring in the settings file, and layout files other people made.
final class SharedFileTests: XCTestCase {
    private func url() -> URL { temporaryHome(self).appendingPathComponent("support/profiles.json") }
    private func json(_ value: some Encodable) -> String { String(decoding: try! JSONEncoder().encode(value), as: UTF8.self) }
    private func file(_ profiles: [Profile] = [], ring: String? = nil, version: Int = 1) -> Data {
        Data("{\"format\":\"swaypad.profiles\",\"version\":\(version),\"profiles\":\(json(profiles))\(ring.map { ",\"ring\":\($0)" } ?? "")}".utf8)
    }
    private func profile(_ controls: [Control], name: String = "Theirs") -> Profile {
        Profile(id: "theirs", name: name, mode: .custom, bundleIDs: ["com.example.app"],
                centre: Field(horizontal: .pair(negative: controls.first, positive: controls.count > 1 ? controls[1] : nil)),
                click: controls.count > 2 ? controls[2] : nil)
    }
    private func ring(_ first: Control) -> Ring { Ring([first]) }
    private func refusal(_ data: Data) -> String {
        do { _ = try ProfileStore(url: url()).validateShared(data); return "accepted" } catch { return error.localizedDescription }
    }

    func testAnOldFileLoadsWithTheShippedRing() throws {
        let url = url()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file([profile([control("Go")])]).write(to: url)
        let store = ProfileStore(url: url)
        XCTAssertNil(store.notice)
        XCTAssertEqual(store.ring, BuiltInProfiles.ring)
        XCTAssertEqual(store.profiles.last?.name, "Theirs")
    }

    func testTheShippedRingIsNotFrozenIntoTheFileAndAChangedOneIsKept() throws {
        let url = url()
        var store = ProfileStore(url: url)
        store.saveRing(BuiltInProfiles.ring)
        XCTAssertFalse(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("\"ring\""))
        var mine = BuiltInProfiles.ring
        mine[3] = nil
        mine[5] = control("Mine")
        store.saveRing(mine)
        XCTAssertEqual(permissions(url), 0o600)
        XCTAssertEqual(ProfileStore(url: url).ring, mine)
        store.resetRing()
        XCTAssertEqual(ProfileStore(url: url).ring, BuiltInProfiles.ring)
        XCTAssertEqual(Ring([control("a")]).slots.count, 8)
        XCTAssertEqual(Ring(Array(repeating: control("a"), count: 20)).slots.count, 8)
    }

    func testADamagedRingCostsOnlyTheRing() throws {
        for damage in ["\"nonsense\"", "{\"slots\":[{\"label\":\"x\",\"symbol\":\"x\",\"commit\":\"release\",\"action\":{\"fly\":{}}}]}", "{}"] {
            let url = url()
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try file([profile([control("Go")])], ring: damage).write(to: url)
            let store = ProfileStore(url: url)
            XCTAssertEqual(store.ring, BuiltInProfiles.ring, damage)
            XCTAssertEqual(store.profiles.last?.name, "Theirs", damage)
            XCTAssertTrue(store.lostOnlyRing)
            XCTAssertTrue(store.notice?.contains("ring") == true)
            let kept = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path).filter { $0.hasPrefix("profiles.damaged-") }
            XCTAssertEqual(kept.count, 1)
            XCTAssertNil(ProfileStore(url: url).notice, "said once")
            XCTAssertEqual(ProfileStore(url: url).profiles.last?.name, "Theirs")
        }
    }

    func testHostileFilesAreRefused() throws {
        XCTAssertTrue(refusal(Data(count: ProfileStore.maxFileSize + 1)).contains("512 KB"))
        XCTAssertTrue(refusal(file(version: 2)).contains("newer Swaypad"))
        XCTAssertTrue(refusal(file()).contains("no profiles"))
        XCTAssertTrue(refusal(file(ring: json(Ring()))).contains("no profiles"), "an empty ring is nothing to accept")
        XCTAssertEqual(refusal(file(ring: json(ring(control("a"))))), "accepted")
        let unknown = String(decoding: file([profile([control("a", .release, .screenshot)])]), as: UTF8.self)
            .replacingOccurrences(of: "screenshot", with: "formatDisk")
        XCTAssertTrue(refusal(Data(unknown.utf8)).contains("a kind of action this Swaypad doesn’t know, “formatDisk”"))
        let nested = String(decoding: file(ring: json(ring(control("a", .release, .sequence([.screenshot]))))), as: UTF8.self)
            .replacingOccurrences(of: "screenshot", with: "formatDisk")
        XCTAssertTrue(refusal(Data(nested.utf8)).contains("formatDisk"))
        XCTAssertTrue(refusal(file(ring: json(ring(control("a", .release, .agent(.nextPrompt)))))).contains("chooser"))
        XCTAssertTrue(refusal(file(ring: json(ring(control("a", .release, .text(String(repeating: "a", count: 2001))))))).contains("2,000"))
        XCTAssertTrue(refusal(file([profile([control("a", .release, .text("a\u{202E}b"))])])).contains("invisible"))
        XCTAssertTrue(refusal(file([profile([control("a", .release, .openApp(bundleID: "../../x y", name: "X"))])])).contains("identifier"))
        XCTAssertEqual(refusal(file([profile([control("a", .release, .text("")), control("b", .release, .openApp(bundleID: "", name: ""))])])), "accepted",
                       "unfinished ones are what the editor saves as you go")
    }

    func testAnOpenedFileIsShownInFullCommandsFirstAndAlwaysNeedsAClickForThem() throws {
        let home = temporaryHome(self)
        let store = ProposalStore(paths: EnginePaths(home: home, helper: home))
        let shared = profile([control("Type", .release, .text("yes\nplease")), control("Deploy", .release, .shell(name: "d", command: "make deploy", directory: nil)),
                              control("Line", .release, .text("one line"))])
        var theirRing = Ring([control("Key", .release, .keystroke(KeyStroke("⌘A", keyCode: 12, command: true))),
                              control("Seq", .release, .sequence([.openApp(bundleID: "com.apple.Terminal", name: "Terminal"), .shell(name: "x", command: "rm\u{202E}x", directory: "~/a")]))])
        theirRing[7] = control("Snippet", .release, .text("a\nb"))
        let proposal = try store.read(file([shared], ring: json(theirRing)), file: "Theirs.swaypad")
        XCTAssertEqual(proposal.file, "Theirs.swaypad")
        XCTAssertEqual(proposal.runs, ["Theirs: Runs the command: make deploy", "Ring: Runs the command: rm⟨U+202E⟩x (in ~/a)",
                                       "Ring: Opens the app: Terminal (com.apple.Terminal)", "Theirs: Types this text:⟨U+000A⟩    yes⟨U+000A⟩    please",
                                       "Theirs: Types this text:⟨U+000A⟩    one line", "Ring: Types this text:⟨U+000A⟩    a⟨U+000A⟩    b",
                                       "Ring: Presses the shortcut: ⌘Q"].map { $0.replacingOccurrences(of: "⟨U+000A⟩", with: "\n") },
                       "the shortcut is spelled from the key pressed, not from what the file calls it")
        guard case .pair(let negative?, let positive?)? = proposal.profiles[0].centre.horizontal else { return XCTFail() }
        XCTAssertEqual(negative.commit, .confirm, "a snippet with a line break could send itself")
        XCTAssertEqual(positive.commit, .confirm)
        XCTAssertEqual(proposal.ring?[1]?.commit, .confirm)
        XCTAssertEqual(proposal.ring?[7]?.commit, .confirm)
        XCTAssertEqual(proposal.ring?[0]?.commit, .release)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.paths.support.path), "opening writes nothing")
    }

    @MainActor
    func testNothingChangesUntilAcceptAndThenBothArrive() throws {
        let home = temporaryHome(self)
        let paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        let engine = LiveEngine(input: ScriptedInputSource(), paths: paths, defaults: defaults, volume: FakeVolume(), actions: FakeActions(),
                                system: FakeSystem(), runner: FakeRunner(), tools: AgentTools(), emergencyKey: false)
        let data = file([profile([control("Go")])], ring: json(ring(control("Theirs"))))
        var proposal = try engine.openLayout(data, file: "a.swaypad")
        XCTAssertEqual(engine.ring, BuiltInProfiles.ring)
        XCTAssertEqual(engine.profiles, BuiltInProfiles.all)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.profiles.path))
        XCTAssertFalse(engine.isIdle, "a restart would forget what is waiting")
        proposal = try engine.openLayout(data, file: "a.swaypad")
        XCTAssertEqual(engine.proposals.count, 1, "opening it twice asks once")
        engine.reject(proposal)
        XCTAssertTrue(engine.proposals.isEmpty)
        XCTAssertEqual(engine.profiles, BuiltInProfiles.all)

        engine.accept(try engine.openLayout(data, file: "a.swaypad"))
        XCTAssertEqual(engine.profiles.last?.name, "Theirs")
        XCTAssertEqual(engine.ring[0]?.label, "Theirs")
        XCTAssertTrue(engine.proposals.isEmpty)
    }

    func testASharedLayoutRoundTrips() throws {
        var store = ProfileStore(url: url())
        store.save(profile([control("Type", .release, .text("hello"))], name: "Mine"))
        let one = try ProfileStore(url: url()).validateShared(try store.export(["theirs"]))
        XCTAssertEqual(one.profiles.map(\.name), ["Mine"])
        XCTAssertNil(one.ring)
        let ringOnly = try ProfileStore(url: url()).validateShared(try store.export([], ring: true))
        XCTAssertTrue(ringOnly.profiles.isEmpty)
        XCTAssertEqual(ringOnly.ring, BuiltInProfiles.ring)
    }
}
