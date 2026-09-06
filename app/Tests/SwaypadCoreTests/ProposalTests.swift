import XCTest
@testable import SwaypadCore
@testable import SwaypadModel

@MainActor
final class ProposalTests: XCTestCase {
    private var home: URL!, paths: EnginePaths!

    override func setUp() async throws {
        home = temporaryHome(self)
        paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
    }

    private func document(_ controls: [Control], name: String = "Notes", id: String = "notes") throws -> Data {
        let profile = Profile(id: id, name: name, mode: .custom, bundleIDs: ["com.apple.Notes"],
                              centre: Field(horizontal: .pair(negative: controls.first, positive: controls.count > 1 ? controls[1] : nil)))
        return try JSONEncoder().encode(ProfileDocument(profiles: [profile]))
    }
    private func engine() -> LiveEngine {
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        let e = LiveEngine(input: ScriptedInputSource(), paths: paths, defaults: defaults, volume: FakeVolume(), actions: FakeActions(),
                           system: FakeSystem(), runner: FakeRunner(), tools: AgentTools(), emergencyKey: false)
        e.start()
        return e
    }

    /// The built `swaypad` tool, run with a temporary home.
    private func swaypad(_ arguments: [String], input: Data? = nil) async throws -> (status: Int32, out: String) {
        let tool = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("swaypad-cli")
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: tool.path), "swaypad-cli was not built")
        let process = Process(), out = Pipe(), stdin = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.environment = ["HOME": home.path]
        process.standardOutput = out; process.standardError = out; process.standardInput = stdin
        try process.run()
        if let input { try stdin.fileHandleForWriting.write(contentsOf: input) }
        try stdin.fileHandleForWriting.close()
        let data = try out.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    func testTheToolProposesAndOnlyAcceptingAppliesIt() async throws {
        let e = engine()
        let danger = Control("Deploy", symbol: "paperplane", .shell(name: "deploy", command: "make deploy", directory: nil))
        let link = Control("Site", symbol: "link", .openURL("https://example.invalid"))
        let result = try await swaypad(["layout", "propose", "-"], input: try document([danger, link]))
        XCTAssertEqual(result.status, 0, result.out)
        XCTAssertTrue(result.out.contains("Runs the command: make deploy"), result.out)

        e.agents.readInbox() // what the watcher does when the tool pings it
        let proposal = try XCTUnwrap(e.proposals.first)
        XCTAssertEqual(proposal.runs, ["Notes: Runs the command: make deploy", "Notes: Opens the link: https://example.invalid"])
        XCTAssertFalse(e.profiles.contains { $0.name == "Notes" }, "nothing applies before accept")
        guard case .pair(let negative?, _)? = proposal.profiles[0].centre.horizontal else { return XCTFail() }
        XCTAssertEqual(negative.commit, .confirm, "a proposed command needs a click")

        e.accept(proposal)
        XCTAssertTrue(e.proposals.isEmpty)
        XCTAssertEqual(e.profiles.last?.name, "Notes")
        XCTAssertFalse(e.profiles.last!.isBuiltIn)
        XCTAssertTrue(engine().proposals.isEmpty, "its file is gone")
    }

    func testProposalsWaitForTheAppAndCanBeRejected() async throws {
        let store = ProposalStore(paths: paths)
        _ = try store.add(try document([Control("Shot", symbol: "camera", .screenshot)], name: "Safari copy", id: "safari"))
        let e = engine()
        let proposal = try XCTUnwrap(e.proposals.first)
        XCTAssertNotEqual(proposal.profiles[0].id, "safari", "never over an existing layout")
        e.reject(proposal)
        XCTAssertTrue(e.proposals.isEmpty)
        XCTAssertTrue(engine().proposals.isEmpty)
        e.accept(proposal)
        XCTAssertFalse(e.profiles.contains { $0.name == "Safari copy" }, "a rejected one can’t be accepted")
    }

    func testBadProposalsAreRefused() async throws {
        let store = ProposalStore(paths: paths)
        XCTAssertThrowsError(try store.add(Data("{}".utf8)))
        XCTAssertThrowsError(try store.add(Data(count: ProfileStore.maxFileSize + 1)))
        let bad = try await swaypad(["layout", "propose", "-"], input: Data("nonsense".utf8))
        XCTAssertEqual(bad.status, 1)
        XCTAssertTrue(bad.out.contains("\"ok\" : false"), bad.out)
        XCTAssertTrue(store.load().isEmpty)
        let good = try document([Control("Shot", symbol: "camera", .screenshot)])
        for _ in 0..<ProposalStore.limit { _ = try store.add(good) }
        XCTAssertThrowsError(try store.add(good))
        // Something else writing into the folder is checked again, and removed.
        let stray = paths.proposals.appendingPathComponent("stray.json")
        try Data("{}".utf8).write(to: stray)
        XCTAssertEqual(store.load().count, ProposalStore.limit)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stray.path))
        XCTAssertEqual(permissions(paths.proposals), 0o700)
    }

    func testTheToolListsChecksAndExplainsItself() async throws {
        let help = try await swaypad(["--help"])
        XCTAssertEqual(help.status, 0)
        XCTAssertTrue(help.out.contains("layout propose"))
        let wrong = try await swaypad(["layout", "apply"])
        XCTAssertEqual(wrong.status, 2)

        let one = try await swaypad(["layout", "list", "safari"])
        let checked = try await swaypad(["layout", "check", "-"], input: Data(one.out.utf8))
        XCTAssertEqual(checked.status, 0, checked.out)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.proposals.path), "checking writes nothing")

        let schema = try await swaypad(["layout", "schema"])
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(schema.out.utf8)) as? [String: Any])
        // Every kind of action the app can save is described.
        let defs = object["$defs"] as! [String: Any], action = defs["action"] as! [String: Any]
        let described = Set((action["properties"] as! [String: Any]).keys)
        let samples: [Action] = [.keystroke(KeyStroke("a", keyCode: 0)), .menu(path: ["A", "B"]), .media(.next), .window(.left), .screenshot, .microphone,
                                 .shortcut(name: "a"), .sendSelection(shortcut: "a"), .shell(name: "a", command: "b", directory: nil),
                                 .openURL("a"), .openApp(bundleID: "a", name: "A"), .text("a"), .agent(.openDiff), .sequence([])]
        let encoded = try samples.map { try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode($0)) as? [String: Any]).keys.first! }
        XCTAssertEqual(described, Set(encoded))
        XCTAssertEqual(ProfileStore.actionKinds, Set(encoded), "what an unknown action is measured against")

        // The example in the help is a document the checker takes.
        let start = try XCTUnwrap(help.out.range(of: "  {\"format\"")), end = try XCTUnwrap(help.out.range(of: "  }]}\n"))
        let example = help.out[start.lowerBound..<end.upperBound]
        let accepted = try await swaypad(["layout", "check", "-"], input: Data(example.utf8))
        XCTAssertEqual(accepted.status, 0, accepted.out)
    }

    func testStatusReadsWhatWasSavedAndLeavesADamagedProfileFileAlone() async throws {
        PrivateFile.makeDirectory(paths.support)
        let session = AgentSession(id: "abc", kind: .codex, project: "Orchard", directory: "/tmp", status: .needsInput, summary: "Asked you a question",
                                   updatedAt: Date(), source: "Codex hook", permissionDetail: nil)
        try JSONEncoder().encode(["codex/abc": SessionStore.Entry(session: session)]).write(to: paths.sessions)
        try Data("damaged".utf8).write(to: paths.profiles)
        let result = try await swaypad(["status"])
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("\"needsYou\" : true"), result.out)
        XCTAssertTrue(result.out.contains("\"project\" : \"Orchard\""))
        _ = try await swaypad(["layout", "list"])
        XCTAssertEqual(try Data(contentsOf: paths.profiles), Data("damaged".utf8))
    }
}
