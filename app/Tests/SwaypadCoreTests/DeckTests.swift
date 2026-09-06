import XCTest
@testable import SwaypadCore

private func entry(_ kind: AgentKind, _ id: String = "abc-123", directory: String = "/tmp", status: AgentStatus = .finished,
                   ended: Bool = false, alive: Bool? = nil, background: Bool? = nil, desktop: Bool? = nil) -> SessionStore.Entry {
    var e = SessionStore.Entry(session: AgentSession(id: id, kind: kind, project: "Orchard", directory: directory, status: status,
                                                     summary: "", updatedAt: Date(), source: "test"))
    e.ended = ended; e.alive = alive; e.background = background; e.desktop = desktop
    return e
}

final class SendPlanTests: XCTestCase {
    private func words(_ plan: SendPlan) -> [String]? {
        switch plan {
        case .run(let program, let arguments, _, _): [program] + arguments
        case .terminal(let program, let arguments, _, _, _): [program] + arguments
        case .blocked: nil
        }
    }

    func testExactArgumentsForEachAgent() {
        let text = "Run the tests and fix what fails."
        XCTAssertEqual(words(.send(text, to: entry(.codex))), ["codex", "queue", "--thread", "abc-123", "--message=\(text)"])
        XCTAssertEqual(words(.send("--help me", to: entry(.codex))), ["codex", "queue", "--thread", "abc-123", "--message=--help me"],
                       "a leading dash stays part of the message")
        guard case .run("t3", let t3, let input, _) = SendPlan.send(text, to: entry(.t3)) else { return XCTFail() }
        XCTAssertEqual(t3, ["thread", "send", "abc-123", "-"])
        XCTAssertEqual(input, text, "the message goes on stdin")
        XCTAssertEqual(words(.send(text, to: entry(.claudeCode, ended: true))), ["claude", "--resume", "abc-123"])
        XCTAssertEqual(words(.send(text, to: entry(.claudeCode, alive: true, background: true))), ["claude", "--resume", "abc-123"])
        XCTAssertEqual(words(.send(text, to: entry(.grok, ended: true))), ["grok", "-r", "abc-123", "-p"])
        XCTAssertEqual(words(.send(text, to: entry(.copilot, ended: true))), ["copilot", "--session-id", "abc-123", "-p"])
        XCTAssertEqual(words(.send(text, to: entry(.droid, ended: true))), ["droid", "exec", "-s", "abc-123"])
    }

    func testBlockedSends() {
        func reason(_ e: SessionStore.Entry, _ text: String = "Keep going, please.") -> String {
            if case .blocked(let reason) = SendPlan.send(text, to: e) { reason } else { "" }
        }
        XCTAssertTrue(reason(entry(.claudeCode, alive: true)).contains("open in a terminal"), "an interactive session")
        XCTAssertTrue(reason(entry(.claudeCode)).contains("open in a terminal"), "one never said to have closed")
        for kind in AgentKind.allCases {
            XCTAssertTrue(reason(entry(kind, status: .needsPermission, ended: true)).contains("permission"), kind.name)
            XCTAssertTrue(reason(entry(kind, status: .needsInput, ended: true)).contains("answer"), kind.name)
        }
        for kind in [AgentKind.grok, .copilot, .droid] {
            XCTAssertFalse(reason(entry(kind)).isEmpty, "\(kind.name) still open")
            XCTAssertFalse(reason(entry(kind, ended: true, desktop: true)).isEmpty, "\(kind.name) desktop chat")
        }
        for kind in [AgentKind.antigravity, .kiro, .openCode] { XCTAssertFalse(reason(entry(kind, ended: true)).isEmpty, kind.name) }
        XCTAssertFalse(reason(entry(.claudeCode, ended: true), "/clear the lot").isEmpty)
        XCTAssertFalse(reason(entry(.claudeCode, ended: true), "!rm -r x").isEmpty)
        XCTAssertFalse(reason(entry(.claudeCode, ended: true), "update").isEmpty, "a lone word could be a subcommand")
        XCTAssertFalse(reason(entry(.claudeCode, ended: true), "--dangerous things").isEmpty)
        XCTAssertFalse(reason(entry(.codex), "   ").isEmpty)
        XCTAssertFalse(reason(entry(.codex, "a; rm -r x")).isEmpty, "an id that isn’t one")
        XCTAssertFalse(reason(entry(.claudeCode, directory: "/no/such/folder", ended: true)).isEmpty)
    }

    func testNewSessionArguments() {
        let text = "Review this diff for bugs."
        func plan(_ kind: AgentKind, _ model: String? = nil, _ effort: String? = nil) -> SendPlan {
            .start(NewSessionSettings(kind: kind, model: model, effort: effort), message: text, in: "/tmp")
        }
        XCTAssertEqual(words(plan(.claudeCode)), ["claude"])
        XCTAssertEqual(words(plan(.claudeCode, "opus", "high")), ["claude", "--model", "opus", "--effort", "high"])
        XCTAssertEqual(words(plan(.codex, "m1", "low")), ["codex", "-C", "/tmp", "-m", "m1", "-c", "model_reasoning_effort=low"])
        XCTAssertEqual(words(plan(.antigravity, nil, "none")), ["agy", "--effort", "none", "-i"])
        XCTAssertEqual(words(plan(.t3)), ["t3", "thread", "start", "/tmp", "-"])
        XCTAssertEqual(words(plan(.t3, "codex/m1", "high")),
                       ["t3", "thread", "start", "/tmp", "-", "--provider", "codex", "--model", "m1", "--option", "reasoningEffort=high"])
        XCTAssertNil(words(plan(.t3, nil, "high")))
        XCTAssertNil(words(plan(.codex, nil, "max")), "a level the tool doesn’t document")
        // With no message, the tool just opens. Only those that document one can start with it.
        func bare(_ kind: AgentKind, _ model: String? = nil, _ effort: String? = nil) -> [String]? {
            words(.start(NewSessionSettings(kind: kind, model: model, effort: effort), in: "/tmp"))
        }
        XCTAssertEqual(bare(.antigravity), ["agy"])
        XCTAssertEqual(bare(.grok, "m", "deep"), ["grok", "--cwd", "/tmp", "-m", "m", "--effort", "deep"])
        XCTAssertEqual(bare(.copilot, nil, "max"), ["copilot", "--effort", "max"])
        XCTAssertEqual(bare(.kiro, "m"), ["kiro-cli", "chat", "--model", "m"])
        XCTAssertEqual(bare(.droid), ["droid"])
        XCTAssertEqual(bare(.openCode), ["opencode"])
        XCTAssertNil(bare(.droid, "m"))
        XCTAssertNil(bare(.kiro, nil, "high"))
        XCTAssertNil(bare(.t3), "T3 Code needs a first message")
        XCTAssertNil(words(plan(.claudeCode, "--dangerously-skip-permissions")))
        for kind in [AgentKind.grok, .copilot, .droid, .kiro, .openCode] { XCTAssertNil(words(plan(kind)), kind.name) }
    }

    /// The real script, run by zsh with `printf` standing in for the agent.
    func testTheScriptPassesTheMessageAsOneArgumentWhateverIsInIt() throws {
        let home = temporaryHome(self)
        let folder = home.appendingPathComponent("it's $(a) folder")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let message = "say \"hi\" 'there' $(touch nope) `touch nope` $HOME ; touch nope\nsecond line\\n * "
        let messageFile = home.appendingPathComponent("message.txt"), script = home.appendingPathComponent("run.command")
        try Data(message.utf8).write(to: messageFile)
        try Data(SendPlan.script(program: "/usr/bin/printf", arguments: ["%s|"], directory: folder.path, messageFile: messageFile.path).utf8).write(to: script)
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-f", script.path]
        process.standardOutput = pipe
        try process.run()
        let out = try pipe.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        XCTAssertEqual(String(decoding: out, as: UTF8.self), message + "|")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("nope").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: messageFile.path), "the message file is removed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: script.path))
    }

    func testInputReachesARealProgram() async {
        let out = await ProcessRunner().run(URL(fileURLWithPath: "/bin/cat"), [], directory: nil, input: Data("on stdin".utf8), log: nil, timeout: 5)
        XCTAssertEqual(out.map { String(decoding: $0.out, as: UTF8.self) }, "on stdin")
        let gone = await ProcessRunner().run(URL(fileURLWithPath: "/usr/bin/true"), [], directory: nil, input: Data(count: 1 << 20), log: nil, timeout: 5)
        XCTAssertEqual(gone?.status, 0, "a program that never reads must not take Swaypad down")
    }

    func testSavedPrompts() throws {
        let home = temporaryHome(self)
        let store = PromptStore(url: home.appendingPathComponent("prompts.json"))
        XCTAssertEqual(store.load(), SavedPrompt.defaults)
        XCTAssertEqual(SavedPrompt.defaults.count, 6)
        let mine = [SavedPrompt(title: "Mine", text: "Do {selection}", target: .newSession)]
        store.save(mine)
        XCTAssertEqual(store.load(), mine)
        XCTAssertEqual(permissions(store.url), 0o600)
        store.save([])
        XCTAssertEqual(store.load(), [], "a deck the user emptied stays empty")
        try Data("not json".utf8).write(to: store.url)
        XCTAssertEqual(store.load(), SavedPrompt.defaults)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: home.path).filter { $0.hasPrefix("prompts.damaged-") }.count, 1)
    }
}

@MainActor
final class DeckEngineTests: XCTestCase {
    private var input: ScriptedInputSource!, system: FakeSystem!, runner: FakeRunner!, paths: EnginePaths!
    private var scripts: [String] = []

    private func engine(_ entries: [SessionStore.Entry], prompts: [SavedPrompt]? = nil) throws -> LiveEngine {
        let home = temporaryHome(self)
        paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        PrivateFile.makeDirectory(paths.support)
        if let prompts { PromptStore(url: paths.prompts).save(prompts) }
        let saved = Dictionary(uniqueKeysWithValues: entries.map { ("\($0.session.kind.rawValue)/\($0.session.id)", $0) })
        try JSONEncoder().encode(saved).write(to: paths.sessions)
        input = ScriptedInputSource(); system = FakeSystem(); runner = FakeRunner()
        let tools = AgentTools(locate: { URL(fileURLWithPath: "/fake/\($0)") })
        let e = LiveEngine(input: input, paths: paths, defaults: defaults, volume: FakeVolume(), actions: FakeActions(),
                           system: system, runner: runner, tools: tools, emergencyKey: false)
        e.agents.openTerminal = { [weak self] in self?.scripts.append($0); return .ok("") }
        e.start()
        return e
    }

    private let left = CGPoint(x: 0.05, y: 0.5)
    private func hold(at p: CGPoint) { input.send(.began(shift: true), .landed(p)) }
    private func slide(_ y: Double) { input.send(.moved(delta: CGPoint(x: 0, y: y), touch: nil)) }
    private func show(_ e: LiveEngine) { if let deck = e.field.deck { e.deckWasShown(deck) } }

    func testSessionsKeepTheirPlacesWhileHeldAndTheWaitingOneLeadsTheNextHold() throws {
        var old = entry(.codex, "old")
        old.session.updatedAt = Date(timeIntervalSinceNow: -100)
        let e = try engine([old, entry(.codex, "new")])
        hold(at: left)
        XCTAssertEqual(e.sessions.map(\.id), ["new", "old"])
        let line = try JSONEncoder().encode(HookRecord(agent: .codex, event: "PermissionRequest", session: "old", directory: "/tmp", date: Date(), tool: "shell"))
        let joined = try JSONEncoder().encode(HookRecord(agent: .codex, event: "UserPromptSubmit", session: "third", directory: "/tmp", date: Date()))
        try (line + Data("\n".utf8) + joined + Data("\n".utf8)).write(to: paths.inbox)
        e.agents.readInbox()
        XCTAssertEqual(e.sessions.map(\.id), ["new", "old", "third"])
        XCTAssertEqual(e.sessions[1].status, .needsPermission)
        input.send(.ended)
        XCTAssertEqual(e.sessions.map(\.id), ["old", "third", "new"])
        hold(at: left)
        XCTAssertEqual(e.sessions.first?.id, "old")
        input.send(.ended)
    }

    func testStartingASessionShowsItsTargetAndNeedsAClick() async throws {
        let e = try engine([entry(.codex)])
        let down = { self.input.send(.moved(delta: CGPoint(x: 0, y: -0.2), touch: nil)) }
        hold(at: CGPoint(x: 0.5, y: 0.5))
        down()
        XCTAssertEqual(e.field.phase, .needsConfirm(.down))
        XCTAssertEqual(e.field.title, "New Claude Code session")
        XCTAssertEqual(e.field.detail, "Orchard")
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertTrue(scripts.isEmpty, "releasing starts nothing")
        hold(at: CGPoint(x: 0.5, y: 0.5))
        down()
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(scripts.count, 1)
        XCTAssertTrue(scripts[0].contains("exec '/fake/claude'\n"), scripts[0])
    }

    func testEffortStepsWithinWhatTheToolDocuments() throws {
        let e = try engine([entry(.codex)])
        var p = e.activeProfile
        p.id = BuiltInProfiles.agentsID; p.mode = .agents
        p.edges.left = .pair(negative: Control("Lower", symbol: "minus", .agent(.lowerEffort), commit: .step),
                             positive: Control("Raise", symbol: "plus", .agent(.raiseEffort), commit: .step))
        e.save(p)
        hold(at: left)
        slide(0.12)
        XCTAssertEqual(e.newSession.effort, "high", "an unset effort counts as the middle")
        XCTAssertEqual(e.field.detail, "high")
        slide(0.33)
        XCTAssertEqual(e.newSession.effort, "max")
        slide(-0.77)
        XCTAssertEqual(e.newSession.effort, "low")
        input.send(.ended)
        e.newSession = NewSessionSettings(kind: .openCode)
        hold(at: left)
        slide(0.12)
        XCTAssertNil(e.newSession.effort)
        guard case .blocked = e.field.phase else { return XCTFail("\(e.field.phase)") }
        input.send(.ended)
    }

    func testChoosingShowsTheWholePromptAndNeverSends() async throws {
        let e = try engine([entry(.codex)])
        hold(at: left)
        XCTAssertNil(e.field.deck)
        slide(0.12)
        XCTAssertEqual(e.field.deck, DeckState(index: 0, count: 6, title: "Keep going", text: "Keep going.", targetName: "Orchard", targetKind: .codex))
        slide(0.11)
        XCTAssertEqual(e.field.deck?.index, 1)
        slide(-0.11)
        XCTAssertEqual(e.field.deck?.index, 0)
        show(e)
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertTrue(runner.calls.isEmpty, "releasing sends nothing")
        XCTAssertNil(e.field.deck)
    }

    func testAClickSendsWhatIsOnScreenOnceAndClearsTheDeck() async throws {
        let e = try engine([entry(.codex)])
        hold(at: left)
        slide(0.12)
        show(e)
        input.send(.click, .click)
        XCTAssertNil(e.field.deck)
        XCTAssertEqual(e.field.phase, .fired(nil, label: "Send prompt"))
        slide(0.3)
        input.send(.ended)
        await e.waitUntilIdle()
        XCTAssertEqual(runner.calls, [["codex", "queue", "--thread", "abc-123", "--message=Keep going."]])
        XCTAssertEqual(e.records.first?.outcome, .fired)
        XCTAssertFalse(e.records.contains { "\($0.label) \($0.explanation)".contains("Keep going") }, "prompts are never recorded")
    }

    func testAClickBeforeThePromptWasDrawnSendsNothing() async throws {
        let e = try engine([entry(.codex)])
        hold(at: left)
        slide(0.12)
        input.send(.click)
        await e.waitUntilIdle()
        XCTAssertTrue(runner.calls.isEmpty)
        XCTAssertEqual(e.records.first?.outcome, .blocked)
        show(e)
        slide(0.11) // a different prompt than the one drawn
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertTrue(runner.calls.isEmpty)
    }

    func testTheFingerHasToHaveLastTouchedThatEdge() async throws {
        let e = try engine([entry(.codex)])
        hold(at: left)
        slide(0.12)
        show(e)
        input.send(.lifted, .landed(left))
        XCTAssertNotNil(e.field.deck, "lifting to slide again keeps the choice")
        input.send(.lifted, .landed(CGPoint(x: 0.5, y: 0.5)))
        XCTAssertNil(e.field.deck)
        input.send(.click)
        await e.waitUntilIdle()
        XCTAssertTrue(runner.calls.isEmpty)
        input.send(.ended)
    }

    func testT3GetsTheMessageOnStdinAfterAFreshLook() async throws {
        let e = try engine([entry(.t3)], prompts: [SavedPrompt(title: "Go", text: "Carry on.")])
        hold(at: left)
        slide(0.12)
        show(e)
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(runner.calls.last, ["t3", "thread", "send", "abc-123", "-"])
        XCTAssertEqual(runner.inputs, ["Carry on."])
    }

    func testAnEndedClaudeSessionOpensTerminalAndAnOpenOneIsBlocked() async throws {
        var e = try engine([entry(.claudeCode, ended: true)])
        hold(at: left)
        slide(0.12)
        show(e)
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(scripts.count, 1)
        XCTAssertTrue(scripts[0].contains("exec '/fake/claude' '--resume' 'abc-123' \"$message\""), scripts[0])
        XCTAssertFalse(scripts[0].contains("Keep going"), "the message is not part of the script")

        scripts = []
        e = try engine([entry(.claudeCode, alive: true)])
        hold(at: left)
        slide(0.12)
        XCTAssertEqual(e.field.deck?.blockedReason, "That session is open in a terminal, so Swaypad can’t type into it.")
        show(e)
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertTrue(scripts.isEmpty)
    }

    func testAQuestionThatArrivesBeforeTheClickBlocksIt() async throws {
        let e = try engine([entry(.codex)])
        hold(at: left)
        slide(0.12)
        show(e)
        PrivateFile.makeDirectory(paths.support)
        let line = try JSONEncoder().encode(HookRecord(agent: .codex, event: "PermissionRequest", session: "abc-123", directory: "/tmp", date: Date(), tool: "shell"))
        try (line + Data("\n".utf8)).write(to: paths.inbox)
        e.agents.readInbox()
        XCTAssertEqual(e.field.deck?.blockedReason, "That session is asking for permission. Answer it there first.")
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertTrue(runner.calls.isEmpty)
    }

    func testAFailedSendSaysSo() async throws {
        let e = try engine([entry(.codex)])
        runner.status = 1
        hold(at: left)
        slide(0.12)
        show(e)
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(e.records.first?.outcome, .blocked)
        guard case .blocked = e.field.phase else { return XCTFail("\(e.field.phase)") }
    }

    func testTheSelectionIsReadAsTheHoldBeginsAndForgotten() async throws {
        let e = try engine([entry(.codex)], prompts: [SavedPrompt(title: "Look", text: "Look at this: {selection}")])
        system.selection = "let x = 1"
        hold(at: left)
        XCTAssertEqual(system.selectionReads, 1)
        system.selection = "changed afterwards"
        slide(0.12)
        XCTAssertEqual(e.field.deck?.text, "Look at this: let x = 1")
        input.send(.ended)
        XCTAssertNil(e.field.deck)

        system.selection = nil
        hold(at: left)
        slide(0.12)
        XCTAssertNotNil(e.field.deck?.blockedReason)
        show(e)
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertTrue(runner.calls.isEmpty)

        system.selection = String(repeating: "a", count: 4001)
        hold(at: left)
        slide(0.12)
        XCTAssertNotNil(e.field.deck?.blockedReason, "too long to show in full")
        input.send(.ended)
    }

    func testTheSelectionIsNotReadWhenNothingWouldUseIt() throws {
        let e = try engine([], prompts: [SavedPrompt(title: "Go", text: "Carry on.")])
        hold(at: left); input.send(.ended)
        XCTAssertEqual(system.selectionReads, 0)
        e.prompts = [SavedPrompt(title: "Look", text: "{selection}")]
        input.send(.began(shift: false), .ended) // Safari's layout has no deck
        XCTAssertEqual(system.selectionReads, 0)
    }

    func testANewSessionPromptNamesItsTargetAndStartsThere() async throws {
        let e = try engine([entry(.codex)], prompts: [SavedPrompt(title: "Review", text: "Review this diff for bugs.", target: .newSession)])
        hold(at: left)
        slide(0.12)
        XCTAssertEqual(e.field.deck?.targetName, "New Claude Code session in Orchard")
        XCTAssertEqual(e.field.deck?.targetKind, .claudeCode)
        show(e)
        input.send(.click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(scripts.count, 1)
        XCTAssertTrue(scripts[0].contains("cd -- '/tmp'"))
        XCTAssertTrue(runner.calls.isEmpty)
    }
}

@MainActor
final class FileScrubTests: XCTestCase {
    private var folder: URL!

    /// A real repository in a temporary folder.
    private func repository(commit: Bool = true) async throws -> String {
        folder = temporaryHome(self).appendingPathComponent("project")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = await git(["init", "-q"])
        try write("one\ntwo\n", "a.txt")
        try write("gone\n", "b.txt")
        _ = await git(["add", "."])
        if commit { _ = await git(["-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", "commit", "-qm", "start"]) }
        return folder.path
    }
    private func git(_ arguments: [String]) async -> String? { await Git(directory: folder.path, runner: ProcessRunner()).run(arguments) }
    private func write(_ text: String, _ name: String) throws { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
    private func read() async -> ChangeList { await ChangeList.read(folder.path, runner: ProcessRunner()) }

    func testRealGitCountsChangesAndNewFiles() async throws {
        _ = try await repository()
        let clean = await read()
        XCTAssertEqual(clean.problem, "There are no uncommitted changes in that folder.")
        try write("one\nthree\nfour\n", "a.txt")
        try FileManager.default.removeItem(at: folder.appendingPathComponent("b.txt"))
        try write("x", "new file – with spaces.txt")
        let list = await read()
        XCTAssertNil(list.problem)
        XCTAssertEqual(list.files, [.init(path: "a.txt", added: 2, removed: 1), .init(path: "b.txt", added: 0, removed: 1),
                                    .init(path: "new file – with spaces.txt", isUntracked: true)])
        XCTAssertEqual(list.scrub(-1)?.index, 2)
        XCTAssertEqual(list.scrub(3)?.path, "a.txt")
        XCTAssertEqual([list.totalAdded, list.totalRemoved], [2, 2])
    }

    func testARepositoryWithNoCommitAndAFolderThatIsNone() async throws {
        _ = try await repository(commit: false)
        let list = await read()
        XCTAssertEqual(list.files.map(\.path), ["a.txt", "b.txt"])
        XCTAssertEqual(list.totalAdded, 3)
        let none = await ChangeList.read(temporaryHome(self).path, runner: ProcessRunner())
        XCTAssertTrue(none.problem?.contains("isn’t a git project") == true)
    }

    func testBinaryOutsidePathsAndTheLimit() throws {
        let list = ChangeList.parse(numstat: "-\t-\timage.png\u{0}1\t0\t../outside\u{0}", untracked: (1...300).map { "f\($0)\u{0}" }.joined())
        XCTAssertEqual(list.files.count, ChangeList.limit)
        XCTAssertEqual(list.files.first, .init(path: "image.png", added: nil, removed: nil))
        XCTAssertFalse(list.files.contains { $0.path.contains("..") })
        let binary = temporaryHome(self).appendingPathComponent("x")
        try Data([1, 0, 2]).write(to: binary)
        XCTAssertTrue(ChangeList.looksBinary(binary))
    }

    func testScrubbingThenClickingOpensThatFile() async throws {
        let directory = try await repository()
        try write("one\ntwo\nthree\n", "a.txt")
        try write("new", "c.txt")
        let home = temporaryHome(self)
        let paths = EnginePaths(home: home, helper: home.appendingPathComponent("swaypad-hook"))
        let defaults = UserDefaults(suiteName: home.appendingPathComponent("defaults").path)!
        defaults.set(false, forKey: "haptics")
        PrivateFile.makeDirectory(paths.support)
        let session = AgentSession(id: "abc", kind: .codex, project: "project", directory: directory, status: .finished, summary: "", updatedAt: Date(), source: "test")
        try JSONEncoder().encode(["codex/abc": SessionStore.Entry(session: session)]).write(to: paths.sessions)
        let input = ScriptedInputSource()
        let e = LiveEngine(input: input, paths: paths, defaults: defaults, volume: FakeVolume(), actions: FakeActions(),
                           system: FakeSystem(), tools: AgentTools(), emergencyKey: false)
        var opened: [URL] = []
        e.agents.openFile = { url, _ in opened.append(url); return .ok("") }
        e.start()

        let bottom = CGPoint(x: 0.5, y: 0.05)
        input.send(.began(shift: true), .landed(bottom), .moved(delta: CGPoint(x: 0.12, y: 0), touch: nil))
        await e.waitUntilIdle()
        XCTAssertEqual(e.field.files, FileScrub(index: 0, count: 2, path: "a.txt", added: 1, removed: 0, isUntracked: false, totalAdded: 1, totalRemoved: 0))
        input.send(.moved(delta: CGPoint(x: 0.11, y: 0), touch: nil))
        XCTAssertEqual(e.field.files?.path, "c.txt")
        XCTAssertEqual(e.field.files?.isUntracked, true)
        input.send(.click, .click, .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(opened.map(\.lastPathComponent), ["c.txt"])
        XCTAssertNil(e.field.files)

        input.send(.began(shift: true), .landed(bottom), .moved(delta: CGPoint(x: 0.12, y: 0), touch: nil), .ended)
        await e.waitUntilIdle()
        XCTAssertEqual(opened.count, 1, "releasing opens nothing")
    }
}

@MainActor
final class TerminalFocusTests: XCTestCase {
    private let runner = FakeRunner()
    private var activated: [String] = []

    private func focus(tmux: Bool = false, tty: [pid_t: String] = [7: "ttys001"], app: String? = TerminalFocus.terminal) -> TerminalFocus {
        var f = TerminalFocus(runner: runner, tmux: tmux ? URL(fileURLWithPath: "/fake/tmux") : nil)
        f.tty = { tty[$0] }
        f.host = { _ in app.map { TerminalFocus.Host(pid: 1, bundleID: $0, name: $0 == TerminalFocus.terminal ? "Terminal" : "Other") } }
        f.activate = { [weak self] in self?.activated.append($0.name) }
        return f
    }

    func testTheTabIsAskedForByItsDevice() async {
        runner.outputs["osascript"] = "found\n"
        let result = await focus().focus(7)
        XCTAssertEqual(result, .ok("Brought its Terminal tab forward."))
        XCTAssertEqual(runner.calls.last?.first, "osascript")
        XCTAssertEqual(runner.calls.last?.last, "/dev/ttys001", "the device is an argument, not part of the script")
        XCTAssertTrue(activated.isEmpty)
    }

    func testARefusalFallsBackToTheAppAndSaysSo() async {
        runner.outputs["osascript"] = "error -1743\n"
        let result = await focus().focus(7)
        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.message.contains("Automation"), result.message)
        XCTAssertEqual(activated, ["Terminal"])
    }

    func testOtherAppsAreOnlyBroughtForward() async {
        let result = await focus(app: "com.mitchellh.ghostty").focus(7)
        XCTAssertEqual(result, .ok("Brought Other forward. Swaypad can’t pick a window or tab in it."))
        XCTAssertTrue(runner.calls.isEmpty, "nothing is asked of an app that isn’t a supported terminal")
        let lost = await focus(app: nil).focus(7)
        XCTAssertFalse(lost.succeeded)
    }

    func testATmuxPaneIsSelectedThenTheWindowShowingIt() async {
        // One answer for both lists: each reader takes only the lines shaped for it.
        runner.outputs["tmux"] = "/dev/ttys001\t$2\t@5\t%9\n/dev/ttys004\t$1\t4242\n"
        runner.outputs["osascript"] = "found"
        let result = await focus(tmux: true).focus(7)
        XCTAssertEqual(result, .ok("Selected its tmux pane. Brought its Terminal tab forward."))
        XCTAssertEqual(runner.calls.filter { $0.first == "tmux" }.map { $0.dropFirst().first ?? "" },
                       ["list-panes", "select-window", "select-pane", "list-clients", "switch-client"])
        XCTAssertTrue(runner.calls.contains(["tmux", "switch-client", "-c", "/dev/ttys004", "-t", "$2"]))
        XCTAssertEqual(runner.calls.last?.last, "/dev/ttys004", "the tab is the one tmux is attached in")
    }

    func testADetachedTmuxSessionIsSaid() async {
        runner.outputs["tmux"] = "/dev/ttys001\t$2\t@5\t%9\n"
        let result = await focus(tmux: true).focus(7)
        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(activated.isEmpty)
    }

    /// Compiled only, against Terminal's own dictionary. Nothing is sent to Terminal.
    func testTheTerminalScriptCompiles() async throws {
        let out = temporaryHome(self).appendingPathComponent("focus.scpt")
        let script = try XCTUnwrap(TerminalFocus.script(for: TerminalFocus.terminal))
        let result = await ProcessRunner().run(URL(fileURLWithPath: "/usr/bin/osacompile"), ["-o", out.path, "-e", script], directory: nil, log: nil, timeout: 20)
        XCTAssertEqual(result?.status, 0)
    }

    func testTheDeviceOfARealProcess() async throws {
        // `script` gives its child a terminal of its own.
        let script = Process()
        script.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        script.arguments = ["-q", "/dev/null", "/bin/sleep", "20"]
        script.standardInput = Pipe(); script.standardOutput = Pipe(); script.standardError = Pipe()
        try script.run()
        defer { script.terminate() }
        var child: pid_t?
        for _ in 0..<50 where child == nil {
            try await Task.sleep(for: .milliseconds(100))
            let out = await ProcessRunner().run(URL(fileURLWithPath: "/usr/bin/pgrep"), ["-P", "\(script.processIdentifier)"], directory: nil, log: nil, timeout: 5)
            child = out.flatMap { pid_t(String(decoding: $0.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let pid = try XCTUnwrap(child)
        defer { kill(pid, SIGTERM) }
        XCTAssertTrue(TerminalFocus.tty(of: pid)?.hasPrefix("ttys") == true)
        XCTAssertNil(TerminalFocus.tty(of: 1))
    }
}

private struct Menu: MenuElement {
    var info: MenuItemInfo
    var items: [Menu] = []
    init(_ title: String, _ items: [Menu] = [], enabled: Bool = true, key: String? = nil, virtualKey: Int? = nil, modifiers: Int = 0) {
        info = MenuItemInfo(title: title, isEnabled: enabled, character: key, virtualKey: virtualKey, modifiers: modifiers)
        self.items = items
    }
    static let line = Menu("", enabled: false)
    static let bar = [
        Menu("Apple", [Menu("Shut Down…")]),
        Menu("File", [Menu("New Tab", key: "t"), line, Menu("Open Recent", [Menu("secret plan.pdf")]), Menu("Share", [Menu("A Person")]),
                      Menu("Export", [Menu("PDF…", enabled: false), Menu("Text…")])]),
        Menu("History", [Menu("Back", key: "["), Menu("My bank", []), Menu("Recently Closed", [Menu("A page")])]),
        Menu("Window", [Menu("Minimize", key: "m"), Menu("Draft to the board", key: "1"), line, Menu("Bring All to Front"), Menu("Private window title")]),
    ]
}

@MainActor
final class MenuTests: XCTestCase {
    func testListingLeavesOutAppleAndTheUsersOwnContent() {
        let list = MenuWalker.list(Menu.bar, windowTitles: ["Draft to the board"])
        XCTAssertEqual(list.map(\.path), [["File", "New Tab"], ["File", "Export", "PDF…"], ["File", "Export", "Text…"],
                                          ["History", "Back"], ["Window", "Minimize"], ["Window", "Bring All to Front"]])
        XCTAssertEqual(list.first?.shortcut, KeyStroke("⌘T", keyCode: 0, command: true))
        XCTAssertEqual(list[1].isEnabled, false)
    }

    func testFindingByTitles() {
        func find(_ path: String...) -> String {
            switch MenuWalker.find(path, in: Menu.bar) {
            case .item(let item): "item \(item.info.title)"
            case .missing: "missing"
            case .disabled: "disabled"
            case .submenu: "submenu"
            case .appleMenu: "apple"
            }
        }
        XCTAssertEqual(find("File", "New Tab"), "item New Tab")
        XCTAssertEqual(find("file", "export", "text..."), "item Text…", "case and dots don’t matter")
        XCTAssertEqual(find("File", "Export", "PDF…"), "disabled")
        XCTAssertEqual(find("File", "Export"), "submenu")
        XCTAssertEqual(find("File", "Print"), "missing")
        XCTAssertEqual(find("File"), "missing")
        XCTAssertEqual(find("Apple", "Shut Down…"), "apple")
    }

    func testShortcutsShownByMenus() {
        XCTAssertEqual(MenuWalker.shortcut(MenuItemInfo(title: "a", virtualKey: 123, modifiers: 2))?.display, "⌥⌘←")
        XCTAssertEqual(MenuWalker.shortcut(MenuItemInfo(title: "a", character: "k", modifiers: 5))?.display, "⌃⇧⌘K")
        XCTAssertEqual(MenuWalker.shortcut(MenuItemInfo(title: "a", virtualKey: 96, modifiers: 8))?.display, "F5")
        XCTAssertNil(MenuWalker.shortcut(MenuItemInfo(title: "a")))
    }

    func testRecordingAKeyPress() throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift], timestamp: 0, windowNumber: 0,
                                                   context: nil, characters: "T", charactersIgnoringModifiers: "T", isARepeat: false, keyCode: 17))
        let stroke = try XCTUnwrap(KeyStroke(event: event))
        XCTAssertEqual(stroke.keyCode, 17)
        XCTAssertTrue(stroke.command && stroke.shift && !stroke.option && !stroke.control)
        XCTAssertTrue(stroke.display.hasPrefix("⇧⌘"), stroke.display)
        XCTAssertEqual(stroke.display.count, 3, "the letter the key types on this layout")
        let up = try XCTUnwrap(NSEvent.keyEvent(with: .keyUp, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                                context: nil, characters: "t", charactersIgnoringModifiers: "t", isARepeat: false, keyCode: 17))
        XCTAssertNil(KeyStroke(event: up))
    }

    func testAMenuCommandSurvivesExportAndImportAndIsCheckedForSize() throws {
        let home = temporaryHome(self)
        var store = ProfileStore(url: home.appendingPathComponent("profiles.json"))
        let control = Control("New tab", symbol: "plus", .menu(path: ["File", "New Tab"]))
        store.save(Profile(id: "mine", name: "Mine", mode: .custom, bundleIDs: ["x.y"], centre: Field(horizontal: .pair(negative: nil, positive: control))))
        let imported = try store.validateImport(try store.export(["mine"]))
        XCTAssertEqual(imported.first?.centre.horizontal, .pair(negative: nil, positive: control))
        store.save(Profile(id: "deep", name: "Deep", mode: .custom, bundleIDs: [], centre: Field(), click: Control("x", symbol: "x", .menu(path: Array(repeating: "a", count: 9)))))
        XCTAssertThrowsError(try store.validateImport(try store.export(["deep"])))
    }
}
