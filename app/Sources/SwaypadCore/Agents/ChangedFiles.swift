import AppKit
import UniformTypeIdentifiers

/// The changed file chosen on the guide, with the project's totals.
public struct FileScrub: Equatable, Sendable {
    public var index: Int
    public var count: Int
    /// Relative to the session's folder.
    public var path: String
    /// nil for a binary or untracked file, which git doesn't count.
    public var added: Int?
    public var removed: Int?
    public var isUntracked: Bool
    public var totalAdded: Int
    public var totalRemoved: Int
    public init(index: Int, count: Int, path: String, added: Int?, removed: Int?, isUntracked: Bool, totalAdded: Int, totalRemoved: Int) {
        self.index = index; self.count = count; self.path = path; self.added = added; self.removed = removed
        self.isUntracked = isUntracked; self.totalAdded = totalAdded; self.totalRemoved = totalRemoved
    }
}

/// What git says is uncommitted in a folder.
struct ChangeList: Equatable {
    struct File: Equatable {
        var path: String
        var added: Int?
        var removed: Int?
        var isUntracked = false
    }
    static let limit = 200

    var files: [File]
    var totalAdded = 0, totalRemoved = 0
    /// Why there is nothing to walk through.
    var problem: String?

    func scrub(_ offset: Int) -> FileScrub? {
        guard !files.isEmpty else { return nil }
        let index = (offset % files.count + files.count) % files.count
        let file = files[index]
        return FileScrub(index: index, count: files.count, path: file.path, added: file.added, removed: file.removed,
                         isUntracked: file.isUntracked, totalAdded: totalAdded, totalRemoved: totalRemoved)
    }

    /// `numstat` and `untracked` are git's NUL separated output.
    static func parse(numstat: String, untracked: String) -> ChangeList {
        var files = [File](), at = [String: Int]()
        for record in numstat.split(separator: "\0") {
            let parts = record.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, isInside(String(parts[2])) else { continue }
            let path = String(parts[2]), added = Int(parts[0]), removed = Int(parts[1])
            if let i = at[path] { // staged and changed again, in a repository with no commit yet
                files[i].added = files[i].added.flatMap { a in added.map { a + $0 } }
                files[i].removed = files[i].removed.flatMap { r in removed.map { r + $0 } }
            } else {
                at[path] = files.count
                files.append(File(path: path, added: added, removed: removed))
            }
        }
        let totalAdded = files.reduce(0) { $0 + ($1.added ?? 0) }, totalRemoved = files.reduce(0) { $0 + ($1.removed ?? 0) }
        files += untracked.split(separator: "\0").map(String.init).filter(isInside).map { File(path: $0, isUntracked: true) }
        return ChangeList(files: Array(files.prefix(limit)), totalAdded: totalAdded, totalRemoved: totalRemoved,
                          problem: files.isEmpty ? "There are no uncommitted changes in that folder." : nil)
    }

    private static func isInside(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.split(separator: "/").contains("..")
    }

    static func read(_ directory: String, runner: CommandRunning) async -> ChangeList {
        func failed(_ reason: String) -> ChangeList { ChangeList(files: [], problem: reason) }
        guard HookIntake.isValidDirectory(directory), FileManager.default.fileExists(atPath: directory) else {
            return failed("That session’s project folder no longer exists.")
        }
        let git = Git(directory: directory, runner: runner)
        guard await git.run(["rev-parse", "--is-inside-work-tree"])?.hasPrefix("true") == true else {
            return failed("That folder isn’t a git project, or git isn’t installed, so there are no changes to show.")
        }
        let flags = ["diff"] + Git.diffFlags + ["--numstat", "-z", "--no-renames", "--relative"]
        var numstat = await git.run(flags + ["HEAD"])
        if numstat == nil { // no commit yet
            let staged = await git.run(flags + ["--cached"]) ?? ""
            numstat = staged + (await git.run(flags) ?? "")
        }
        let untracked = await git.run(["ls-files", "--others", "--exclude-standard", "-z"]) ?? ""
        return parse(numstat: numstat ?? "", untracked: untracked)
    }

    /// Opens a changed file in the default text editor. Never in whatever its type would start,
    /// which for some files means running them.
    @MainActor
    static func open(_ file: URL, isBinary: Bool) async -> ActionResult {
        if isBinary {
            NSWorkspace.shared.activateFileViewerSelecting([file])
            return .ok("That file isn’t text, so it was shown in Finder.")
        }
        guard let editor = NSWorkspace.shared.urlForApplication(toOpen: .plainText) else { return .failed("No text editor was found to open it.") }
        do {
            _ = try await NSWorkspace.shared.open([file], withApplicationAt: editor, configuration: .init())
            return .ok("Opened the changed file.")
        } catch { return .failed("The editor would not open that file.") }
    }

    /// Whether the start of the file looks like something a text editor can't show.
    static func looksBinary(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 4096))?.contains(0) == true
    }
}

/// git, told not to run anything a repository's own config names.
struct Git {
    let directory: String
    let runner: CommandRunning
    static let diffFlags = ["--no-ext-diff", "--no-textconv", "--no-color"]

    func run(_ arguments: [String]) async -> String? {
        // No optional locks, so an agent working in the same folder is never made to wait.
        let safe = ["-C", directory, "--no-pager", "--no-optional-locks", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "diff.external="]
        guard let out = await runner.run(URL(fileURLWithPath: "/usr/bin/git"), safe + arguments, directory: nil, log: nil, timeout: 20),
              out.status == 0 else { return nil }
        return String(decoding: out.out, as: UTF8.self)
    }
}
