import XCTest
@testable import SwaypadCore

/// A throwaway home folder, so no test can reach the real one.
func temporaryHome(_ test: XCTestCase) -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("swaypad-test-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    test.addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    return url
}

func permissions(_ url: URL) -> Int {
    ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int) ?? -1
}

func control(_ label: String, _ commit: Commit = .release, _ action: Action = .media(.playPause)) -> Control {
    Control(label, symbol: "circle", action, commit: commit)
}
