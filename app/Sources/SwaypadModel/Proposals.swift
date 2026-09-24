import Foundation

/// A layout change an agent or script asked for. Nothing in it applies until the user accepts it.
public struct ProfileProposal: Identifiable, Equatable, Sendable {
    public var id: String
    public var date: Date
    /// Checked like an imported file. Accepting adds them; nothing is overwritten.
    public var profiles: [Profile]
    /// Everything in them that runs or opens something, in full.
    public var runs: [String]
    public init(id: String, date: Date, profiles: [Profile]) {
        self.id = id; self.date = date; self.profiles = profiles.map(\.confirmingCommands)
        runs = ProfileProposal.runs(in: profiles)
    }

    public static func runs(in profiles: [Profile]) -> [String] {
        func words(_ action: Action) -> [String] {
            switch action {
            case .shell(_, let command, let directory): ["Runs the command: \(command)" + (directory.map { " (in \($0))" } ?? "")]
            case .openURL(let link): ["Opens the link: \(link)"]
            case .shortcut(let name): ["Runs the shortcut: \(name)"]
            case .sendSelection(let name): ["Sends your selected text to the shortcut: \(name)"]
            case .menu(let path): ["Chooses the menu command: \(path.joined(separator: " › "))"]
            case .sequence(let steps): steps.flatMap(words)
            case .keystroke, .media, .window, .screenshot, .microphone, .agent: []
            }
        }
        return profiles.flatMap { p in p.everyControl.flatMap { words($0.action).map { "\(p.name): \($0)" } } }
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
        func runsCommand(_ action: Action) -> Bool {
            switch action {
            case .shell: true
            case .sequence(let steps): steps.contains(where: runsCommand)
            default: false
            }
        }
        func guarded(_ control: Control?) -> Control? {
            guard var control, runsCommand(control.action) else { return control }
            control.commit = .confirm
            return control
        }
        func axis(_ axis: FieldAxis?) -> FieldAxis? {
            guard case .pair(let negative, let positive)? = axis else { return axis }
            return .pair(negative: guarded(negative), positive: guarded(positive))
        }
        var p = self
        p.centre = Field(vertical: axis(centre.vertical), horizontal: axis(centre.horizontal))
        for area in Area.allCases where area != .centre { p.edges[area] = axis(edges[area]) }
        return p
    }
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
                  let data = try? Data(contentsOf: url), let profiles = try? checker.validateImport(data) else {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
            return ProfileProposal(id: String(name.dropLast(5)), date: written?[.modificationDate] as? Date ?? Date(), profiles: profiles)
        }
        return Array(found.sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(Self.limit))
    }

    /// Checks `data`, writes it, and tells a running Swaypad to look.
    public func add(_ data: Data) throws -> ProfileProposal {
        let profiles = try ProfileStore(url: paths.profiles, readOnly: true).validateImport(data)
        guard names.count < Self.limit else { throw ProfileError("\(Self.limit) proposals are already waiting. Accept or reject some in Swaypad first.") }
        let id = UUID().uuidString
        PrivateFile.makeDirectory(paths.support)
        guard PrivateFile.write(data, to: file(id)) else { throw ProfileError("The proposal could not be written.") }
        // Swaypad watches this file for agent events; an empty line wakes it.
        let inbox = open(paths.inbox.path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW, 0o600)
        if inbox >= 0 { _ = write(inbox, "\n", 1); close(inbox) }
        return ProfileProposal(id: id, date: Date(), profiles: profiles)
    }

    public func remove(_ id: String) {
        guard names.contains("\(id).json") else { return }
        try? FileManager.default.removeItem(at: file(id))
    }
}
