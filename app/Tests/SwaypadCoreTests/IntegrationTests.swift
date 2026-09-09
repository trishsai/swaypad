import XCTest
@testable import SwaypadCore

final class IntegrationTests: XCTestCase {
    private func setUpPaths(_ folder: String = "apps") throws -> (EnginePaths, HookInstaller) {
        let home = temporaryHome(self)
        let helper = home.appendingPathComponent("\(folder)/swaypad-hook")
        try FileManager.default.createDirectory(at: helper.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: helper.path, contents: Data("#!/bin/sh\n".utf8), attributes: [.posixPermissions: 0o755])
        let paths = EnginePaths(home: home, helper: helper)
        return (paths, HookInstaller(paths: paths))
    }
    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    private func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }
    private func backups(_ url: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)) ?? []).filter { $0.contains("swaypad-backup") }
    }

    private let existing = """
    {
      "zeta": 1.50,
      "model": "opus",
      "big": 12345678901234567890,
      "note": "caf\\u00e9 https:\\/\\/x",
      "hooks": {
        "Stop": [
          {
            "hooks": [
              {
                "type": "command",
                "command": "say done"
              }
            ]
          }
        ],
        "PreToolUse": [
          {
            "matcher": "Bash",
            "hooks": []
          }
        ]
      },
      "permissions": {
        "allow": [],
        "deny": {}
      }
    }

    """

    func testInstallThenRemoveLeavesTheFileAsItWas() throws {
        let (paths, installer) = try setUpPaths()
        try write(existing, to: paths.claudeSettings)
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: paths.claudeSettings.path)
        XCTAssertFalse(installer.isInstalled(.claudeCode))
        try installer.install(.claudeCode)
        XCTAssertTrue(installer.isInstalled(.claudeCode))
        let installed = try read(paths.claudeSettings)
        for kept in ["\"zeta\": 1.50", "12345678901234567890", "caf\\u00e9 https:\\/\\/x", "say done", "\"matcher\": \"Bash\""] { XCTAssertTrue(installed.contains(kept), kept) }
        XCTAssertLessThan(installed.range(of: "\"zeta\"")!.lowerBound, installed.range(of: "\"model\"")!.lowerBound, "key order kept")
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(installed.utf8)) as? [String: Any])
        let hooks = try XCTUnwrap(root["hooks"] as? [String: [[String: Any]]])
        XCTAssertEqual(hooks["Stop"]?.count, 2)
        let ours = try XCTUnwrap((hooks["PermissionRequest"]?.first?["hooks"] as? [[String: Any]])?.first)
        XCTAssertEqual(ours["command"] as? String, paths.helper.path)
        XCTAssertEqual(ours["args"] as? [String], ["claude"])
        XCTAssertEqual(ours["async"] as? Bool, true)
        XCTAssertEqual(backups(paths.claudeSettings).count, 1)
        XCTAssertEqual(permissions(paths.claudeSettings), 0o640)

        try installer.install(.claudeCode)
        XCTAssertEqual(try read(paths.claudeSettings), installed, "installing twice changes nothing")
        XCTAssertEqual(backups(paths.claudeSettings).count, 1)

        try installer.remove(.claudeCode)
        XCTAssertEqual(try read(paths.claudeSettings), existing)
        XCTAssertFalse(installer.isInstalled(.claudeCode))
        let count = backups(paths.claudeSettings).count
        try installer.remove(.claudeCode)
        XCTAssertEqual(backups(paths.claudeSettings).count, count, "nothing to remove, nothing written")
    }

    func testCreatesMissingFilesAndRemovesCleanly() throws {
        let (paths, installer) = try setUpPaths("My Apps/it's here")
        try installer.install(.codex)
        XCTAssertEqual(permissions(paths.codexHooks), 0o600)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: paths.codexHooks)) as? [String: Any])
        let stop = try XCTUnwrap((root["hooks"] as? [String: [[String: Any]]])?["Stop"]?.first?["hooks"] as? [[String: Any]])
        let command = try XCTUnwrap(stop.first?["command"] as? String)
        XCTAssertEqual(command, Shell.quote(paths.helper.path) + " codex")
        XCTAssertTrue(installer.isInstalled(.codex))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.home.appendingPathComponent(".codex/config.toml").path), "notify is never touched")
        try installer.remove(.codex)
        XCTAssertFalse(installer.isInstalled(.codex))
        XCTAssertEqual(try read(paths.codexHooks), "{}\n")
        try installer.remove(.claudeCode)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.claudeSettings.path))
    }

    func testRefusesWhatItCannotParse() throws {
        let (paths, installer) = try setUpPaths()
        for broken in ["{ \"a\": 1, }", "// comment\n{}", "[1]", "{\"hooks\": 3}", "{\"hooks\": {\"Stop\": {}}}", "{"] {
            try write(broken, to: paths.claudeSettings)
            XCTAssertThrowsError(try installer.install(.claudeCode), broken)
            XCTAssertEqual(try read(paths.claudeSettings), broken)
        }
        XCTAssertEqual(backups(paths.claudeSettings), [])
    }

    func testWritesThroughASymlink() throws {
        let (paths, installer) = try setUpPaths()
        let real = paths.home.appendingPathComponent("dotfiles/settings.json")
        try write("{\n  \"a\": true\n}\n", to: real)
        try FileManager.default.createDirectory(at: paths.claudeSettings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: paths.claudeSettings, withDestinationURL: real)
        try installer.install(.claudeCode)
        XCTAssertNotNil(try? FileManager.default.destinationOfSymbolicLink(atPath: paths.claudeSettings.path), "still a link")
        XCTAssertTrue(try read(real).contains("swaypad-hook"))
    }

    func testMissingHelperIsReported() {
        let home = temporaryHome(self)
        XCTAssertThrowsError(try HookInstaller(paths: EnginePaths(home: home, helper: home.appendingPathComponent("gone"))).install(.codex))
    }

    func testQuotingSurvivesTheShell() throws {
        for nasty in ["a b", "it's", "'; rm -rf / #", "$(whoami) `id` \\ \"q\"", "-n", "line\nbreak"] {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-fc", "printf %s \(Shell.quote(nasty))"]
            process.standardOutput = pipe
            try process.run()
            let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            XCTAssertEqual(out, nasty)
        }
    }

    func testSessionIDs() {
        for good in ["0f9a-12bc", "abc_DEF-9"] { XCTAssertTrue(HookIntake.isValidID(good), good) }
        for bad in ["", "-x", "a b", "a;b", "a/b", "$(x)", "é", String(repeating: "a", count: 129)] { XCTAssertFalse(HookIntake.isValidID(bad), bad) }
    }

    func testHowEachSessionIsOpened() {
        let folder = temporaryHome(self).appendingPathComponent("o'brien app")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func entry(_ kind: AgentKind, id: String = "abc", alive: Bool? = nil, ended: Bool = false, link: String? = nil) -> SessionStore.Entry {
            SessionStore.Entry(session: AgentSession(id: id, kind: kind, project: "p", directory: folder.path, status: .finished, summary: "", updatedAt: .now, source: ""),
                               ended: ended, alive: alive, link: link)
        }
        func plan(_ e: SessionStore.Entry, app: Bool = false) -> OpenPlan { OpenPlan.make(e, hasCodexApp: app, tool: nil) }
        XCTAssertEqual(plan(entry(.claudeCode, alive: true)), .stillRunning)
        XCTAssertEqual(plan(entry(.claudeCode)), .stillRunning, "unknown is treated as open, so it is not run twice")
        guard case .terminal(let script) = plan(entry(.claudeCode, alive: false)) else { return XCTFail() }
        XCTAssertTrue(script.contains("cd -- \(Shell.quote(folder.path)) || exit 1\nexec 'claude' '--resume' 'abc'"), script)
        guard case .terminal = plan(entry(.claudeCode, ended: true)) else { return XCTFail() }
        var busy = entry(.claudeCode, alive: false)
        busy.session.status = .working
        XCTAssertEqual(plan(busy), .stillRunning, "a busy session the list missed is not resumed")
        XCTAssertEqual(plan(entry(.codex), app: true), .link(URL(string: "codex://threads/abc")!))
        guard case .terminal(let codex) = plan(entry(.codex)) else { return XCTFail() }
        XCTAssertTrue(codex.contains("exec 'codex' 'resume' 'abc'"))
        XCTAssertEqual(plan(entry(.t3, link: "https://app.t3.codes/threads/e/t")), .link(URL(string: "https://app.t3.codes/threads/e/t")!))
        guard case .unavailable = plan(entry(.t3, link: "https://evil.example/threads/e/t")) else { return XCTFail() }
        guard case .unavailable = plan(entry(.codex, id: "a; rm -rf /")) else { return XCTFail() }
    }
}
