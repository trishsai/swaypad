import XCTest
@testable import SwaypadCore

final class ProfileStoreTests: XCTestCase {
    private func url() -> URL { temporaryHome(self).appendingPathComponent("support/profiles.json") }
    private func mine(_ id: String = "mine", apps: [String] = ["com.example.app"]) -> Profile {
        Profile(id: id, name: "Mine", mode: .custom, bundleIDs: apps, centre: Field(vertical: .pair(negative: nil, positive: control("Go", .release, .openURL("https://example.com")))))
    }
    private func file(_ profiles: String, format: String = "swaypad.profiles", version: Int = 1) -> Data {
        Data(#"{"format":"\#(format)","version":\#(version),"profiles":\#(profiles)}"#.utf8)
    }
    private func json(_ p: Profile) -> String { String(decoding: try! JSONEncoder().encode(p), as: UTF8.self) }
    private func message(_ data: Data) -> String {
        do { _ = try ProfileStore(url: url()).validateImport(data); return "accepted" } catch { return error.localizedDescription }
    }

    func testRoundTripKeepsOnlyWhatChanged() throws {
        let url = url()
        var store = ProfileStore(url: url)
        XCTAssertEqual(store.profiles, BuiltInProfiles.all)
        var safari = store.profiles.first { $0.id == "safari" }!
        safari.sensitivity = 1.5
        store.save(safari)
        store.save(mine())
        store.save(store.profiles.first { $0.id == "xcode" }!)
        XCTAssertEqual(permissions(url), 0o600)
        let saved = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        XCTAssertFalse(saved.contains("com.apple.dt.Xcode"), "an untouched built-in is not frozen into the file")

        var again = ProfileStore(url: url)
        XCTAssertNil(again.notice)
        XCTAssertEqual(again.profiles, store.profiles)
        XCTAssertEqual(again.profile(for: "com.apple.Safari").sensitivity, 1.5)
        XCTAssertEqual(again.profile(for: "com.example.app").id, "mine")
        XCTAssertEqual(again.profile(for: "com.unknown").id, BuiltInProfiles.systemID)
        XCTAssertEqual(again.profile(for: nil).id, BuiltInProfiles.systemID)

        again.reset("safari")
        again.delete("mine")
        again.delete("chrome")
        XCTAssertNil(ProfileStore(url: url).notice, "an emptied file is not reported as damaged")
        XCTAssertEqual(ProfileStore(url: url).profiles, BuiltInProfiles.all)
    }

    func testOwnProfileWinsOverBuiltIn() {
        var store = ProfileStore(url: url())
        store.save(mine("custom-safari", apps: ["com.apple.Safari"]))
        XCTAssertEqual(store.profile(for: "com.apple.Safari").id, "custom-safari")
    }

    func testImportedSystemAndAgentProfilesAreUsed() throws {
        var store = ProfileStore(url: url())
        var edited = store.profiles.first { $0.id == BuiltInProfiles.systemID }!
        edited.sensitivity = 2
        store.save(edited)
        let imported = try store.validateImport(store.export([BuiltInProfiles.systemID, BuiltInProfiles.agentsID]))
        imported.forEach { store.save($0) }
        XCTAssertEqual(store.profile(for: "com.unknown").id, imported[0].id)
        XCTAssertEqual(store.agentLayer.id, imported[1].id)
    }

    func testDamagedFileIsKeptAndReported() throws {
        let url = url()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: url)
        let store = ProfileStore(url: url)
        XCTAssertEqual(store.profiles, BuiltInProfiles.all)
        XCTAssertNotNil(store.notice)
        let kept = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path).filter { $0.hasPrefix("profiles.damaged-") }
        XCTAssertEqual(kept.count, 1)
    }

    func testExportThenImportGivesNewIDsToDuplicates() throws {
        var store = ProfileStore(url: url())
        store.save(mine())
        let data = try store.export(["mine", "safari"])
        let imported = try store.validateImport(data)
        XCTAssertEqual(imported.count, 2)
        XCTAssertTrue(Set(imported.map(\.id)).isDisjoint(with: Set(store.profiles.map(\.id))))
        XCTAssertTrue(imported.allSatisfy { !$0.isBuiltIn })
        XCTAssertEqual(store.profiles.count, BuiltInProfiles.all.count + 1, "import saves nothing by itself")
        let twins = try store.validateImport(file("[\(json(mine("x"))),\(json(mine("x")))]"))
        XCTAssertNotEqual(twins[0].id, twins[1].id)
    }

    func testHostileFilesAreRefusedOrTamed() throws {
        XCTAssertEqual(message(Data("hello".utf8)), "That isn’t a Swaypad profile file.")
        XCTAssertEqual(message(file("[]", format: "other")), "That isn’t a Swaypad profile file.")
        XCTAssertTrue(message(file("[]", version: 2)).contains("newer Swaypad"))
        XCTAssertTrue(message(file("[]")).contains("no profiles"))
        XCTAssertTrue(message(Data(count: ProfileStore.maxFileSize + 1)).contains("512 KB"))
        let good = json(mine())
        XCTAssertTrue(message(file("[\(good.replacingOccurrences(of: "\"custom\"", with: "\"grid\""))]")).contains("doesn’t know"))
        XCTAssertTrue(message(file("[\(good.replacingOccurrences(of: "openURL", with: "launchMissiles"))]")).contains("a kind of action this Swaypad doesn’t know, “launchMissiles”"))
        XCTAssertTrue(message(file("[\(good.replacingOccurrences(of: "\"release\"", with: "\"instantly\""))]")).contains("doesn’t know"))
        XCTAssertTrue(message(file(#"[{"id":"x"}]"#)).contains("is missing"))

        var long = mine()
        long.click = control("Run", .confirm, .shell(name: "n", command: String(repeating: "a", count: 5000), directory: nil))
        XCTAssertTrue(message(file("[\(json(long))]")).contains("a command longer than"))
        var deep = mine()
        deep.click = control("Deep", .confirm, .sequence([.sequence([.sequence([.sequence([.screenshot])])])]))
        XCTAssertTrue(message(file("[\(json(deep))]")).contains("nested"))

        var wild = mine("system")
        wild.sensitivity = 1e9
        wild.isBuiltIn = true
        wild.name = String(repeating: "n", count: 500)
        let tamed = try ProfileStore(url: url()).validateImport(file("[\(json(wild))]"))[0]
        XCTAssertEqual(tamed.sensitivity, 4)
        XCTAssertFalse(tamed.isBuiltIn)
        XCTAssertEqual(tamed.name.count, 80)
        XCTAssertNotEqual(tamed.id, "system")
    }
}
