import Foundation

/// A layout change an agent or script asked for. Nothing in it applies until the user accepts it.
public struct ProfileProposal: Identifiable, Equatable, Sendable {
    public var id: String
    public var date: Date
    /// Checked like an imported file. Accepting adds them; nothing is overwritten.
    public var profiles: [Profile]
    /// The ring that would replace the user's, if one came with them.
    public var ring: Ring?
    /// Everything in them that runs, types, presses or opens something, in full. Commands come first.
    public var runs: [String]
    /// The name of the file the user opened. Nil when an agent or script suggested it.
    public var file: String?
    public init(id: String, date: Date, profiles: [Profile], ring: Ring? = nil, file: String? = nil) {
        self.id = id; self.date = date; self.profiles = profiles.map(\.confirmingCommands)
        self.ring = ring?.confirmingCommands
        self.file = file
        runs = ProfileProposal.runs(in: profiles, ring: ring)
    }

    public static func runs(in profiles: [Profile], ring: Ring? = nil) -> [String] {
        // Commands, then what else reaches outside Swaypad, then text, then keys.
        func words(_ action: Action) -> [(rank: Int, line: String)] {
            switch action {
            case .shell(_, let command, let directory): [(0, "Runs the command: \(command)" + (directory.map { " (in \($0))" } ?? ""))]
            case .shortcut(let name): [(1, "Runs the shortcut: \(name)")]
            case .sendSelection(let name): [(1, "Sends your selected text to the shortcut: \(name)")]
            case .openURL(let link): [(2, "Opens the link: \(link)")]
            case .openApp(let bundleID, let name): [(2, "Opens the app: \(name) (\(bundleID))")]
            case .menu(let path): [(3, "Chooses the menu command: \(path.joined(separator: " › "))")]
            case .text(let snippet): [(4, "Types this text:\n" + snippet.split(separator: "\n", omittingEmptySubsequences: false).map { "    \($0)" }.joined(separator: "\n"))]
            case .keystroke(let stroke): [(5, "Presses the shortcut: \(stroke.spelled)")]
            case .sequence(let steps): steps.flatMap(words)
            case .media, .window, .screenshot, .microphone, .agent: []
            }
        }
        var found: [(rank: Int, line: String)] = []
        func add(_ controls: [Control], _ place: String) {
            for control in controls { found += words(control.action).map { ($0.rank, visible("\(place): \($0.line)")) } }
        }
        for p in profiles { add(p.everyControl, p.name) }
        add(ring?.slots.compactMap { $0 } ?? [], "Ring")
        var seen = Set<String>()
        return found.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map(\.element.line).filter { seen.insert($0).inserted }
    }

    /// Characters that would hide or reorder what is being reviewed are written out instead.
    static func visible(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if Snippet.allowed(scalar) { out.append(scalar) }
            else { out.append(contentsOf: "⟨U+\(String(format: "%04X", scalar.value))⟩".unicodeScalars) }
        }
        return String(out)
    }
}

public extension KeyStroke {
    /// From the key and modifiers that are really pressed. `display` is only what a file claims.
    var spelled: String {
        let names: [UInt16: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "Return", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\",
            43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete", 53: "Esc", 76: "Enter",
            115: "Home", 116: "Page Up", 117: "Forward Delete", 119: "End", 121: "Page Down", 123: "←", 124: "→", 125: "↓", 126: "↑",
        ]
        return (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + (names[keyCode] ?? "key \(keyCode)")
    }
}

extension Profile {
    package var everyControl: [Control] {
        var found: [Control] = []
        for axis in [centre.vertical, centre.horizontal] + Area.allCases.map({ edges[$0] }) {
            if case .pair(let negative, let positive)? = axis { found += [negative, positive].compactMap { $0 } }
        }
        return found + (click.map { [$0] } ?? [])
    }

    /// A saved command someone else wrote never runs from a slide alone.
    var confirmingCommands: Profile {
        func guarded(_ control: Control?) -> Control? { control?.guardedWhenShared }
        func axis(_ axis: FieldAxis?) -> FieldAxis? {
            guard case .pair(let negative, let positive)? = axis else { return axis }
            return .pair(negative: guarded(negative), positive: guarded(positive))
        }
        var p = self
        p.centre.vertical = axis(centre.vertical)
        p.centre.horizontal = axis(centre.horizontal)
        for area in Area.allCases where area != .centre { p.edges[area] = axis(edges[area]) }
        return p
    }
}

extension Control {
    /// A command, or a snippet that could send itself with its line break, waits for a click.
    var guardedWhenShared: Control {
        func risky(_ action: Action) -> Bool {
            switch action {
            case .shell: true
            case .text(let snippet): Snippet.hasLineBreak(snippet)
            case .sequence(let steps): steps.contains(where: risky)
            default: false
            }
        }
        var control = self
        if risky(action) { control.commit = .confirm }
        return control
    }
}

extension Ring {
    var confirmingCommands: Ring { Ring(slots.map { $0?.guardedWhenShared }) }
}

/// The private folder proposals wait in, one file each.
public struct ProposalStore {
    public static let limit = 20
    let paths: EnginePaths
    public init(paths: EnginePaths) { self.paths = paths }

    private func file(_ id: String) -> URL { paths.proposals.appendingPathComponent("\(id).json") }

    private var names: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: paths.proposals.path)) ?? [])
            .filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }
    }

    /// Oldest first. A file that doesn't pass the checks is deleted.
    public func load() -> [ProfileProposal] {
        let files = names
        if files.isEmpty { return [] }
        let checker = ProfileStore(url: paths.profiles, readOnly: true)
        let found = files.compactMap { name -> ProfileProposal? in
            let url = paths.proposals.appendingPathComponent(name)
            let written = (try? FileManager.default.attributesOfItem(atPath: url.path))
            guard let size = written?[.size] as? Int, size <= ProfileStore.maxFileSize,
                  let data = try? Data(contentsOf: url), let document = try? checker.validateShared(data) else {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
            return ProfileProposal(id: String(name.dropLast(5)), date: written?[.modificationDate] as? Date ?? Date(), profiles: document.profiles, ring: document.ring)
        }
        return Array(found.sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(Self.limit))
    }

    /// Checks a file the user opened. It is held in memory, not written, until they answer.
    public func read(_ data: Data, file name: String) throws -> ProfileProposal {
        let document = try ProfileStore(url: paths.profiles, readOnly: true).validateShared(data)
        return ProfileProposal(id: "file-" + UUID().uuidString, date: Date(), profiles: document.profiles, ring: document.ring,
                               file: ProfileProposal.visible(String(name.prefix(120))))
    }

    /// Checks `data`, writes it, and tells a running Swaypad to look.
    public func add(_ data: Data) throws -> ProfileProposal {
        let document = try ProfileStore(url: paths.profiles, readOnly: true).validateShared(data)
        guard names.count < Self.limit else { throw ProfileError("\(Self.limit) proposals are already waiting. Accept or reject some in Swaypad first.") }
        let id = UUID().uuidString
        PrivateFile.makeDirectory(paths.support)
        guard PrivateFile.write(data, to: file(id)) else { throw ProfileError("The proposal could not be written.") }
        // Swaypad watches this file for agent events; an empty line wakes it.
        let inbox = open(paths.inbox.path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW, 0o600)
        if inbox >= 0 { _ = write(inbox, "\n", 1); close(inbox) }
        return ProfileProposal(id: id, date: Date(), profiles: document.profiles, ring: document.ring)
    }

    public func remove(_ id: String) {
        guard names.contains("\(id).json") else { return }
        try? FileManager.default.removeItem(at: file(id))
    }
}
