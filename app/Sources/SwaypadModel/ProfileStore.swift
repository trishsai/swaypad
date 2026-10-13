import Foundation

public struct ProfileError: LocalizedError, Equatable {
    public var message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

/// Built-ins come from the app. The file holds only what the user changed or made, so a built-in
/// that was never edited picks up improvements with each update.
public struct ProfileStore {
    public static let maxFileSize = 512 * 1024
    private static let maxProfiles = 200, maxSteps = 10, maxDepth = 3
    package static let maxMenuDepth = 6

    private let url: URL
    private var own: [Profile] = []
    /// The user's ring, kept only while it differs from the one that ships.
    private var ownRing: Ring?
    /// Set when the saved file could not be read.
    public private(set) var notice: String?
    /// The notice is about the ring alone.
    public private(set) var lostOnlyRing = false

    /// `readOnly` leaves a damaged file where it is, for anything that only looks.
    public init(url: URL, readOnly: Bool = false) {
        self.url = url
        guard let data = try? Data(contentsOf: url) else { return }
        do {
            // Our own file is empty once every change has been undone. That is not damage.
            let document = try Self.decode(data, allowEmpty: true)
            own = document.profiles.map(Self.upgraded)
            ownRing = document.ring == BuiltInProfiles.ring ? nil : document.ring
        } catch {
            // A ring that can't be read costs the ring, not the profiles beside it.
            let rest = try? Self.decode(data, allowEmpty: true, readingRing: false)
            own = rest?.profiles.map(Self.upgraded) ?? []
            lostOnlyRing = rest != nil
            if readOnly { notice = rest == nil ? "The saved profiles could not be read." : "The saved ring could not be read."; return }
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = url.deletingLastPathComponent().appendingPathComponent("profiles.damaged-\(stamp).json")
            if rest != nil {
                let kept = (try? FileManager.default.copyItem(at: url, to: backup)) != nil
                // Rewritten only once a copy of the old file is safe.
                if kept { write() }
                notice = "Your saved ring could not be read, so Swaypad started with the default one. Your profiles are fine."
                    + (kept ? " The old file is kept as \(backup.lastPathComponent)." : "")
            } else {
                let kept = (try? FileManager.default.moveItem(at: url, to: backup)) != nil
                notice = "Your saved profiles could not be read, so Swaypad started with the built-in ones."
                    + (kept ? " The old file is kept as \(backup.lastPathComponent)." : "")
            }
        }
    }

    /// A layout saved by an earlier Swaypad, brought up to date as it is read.
    private static func upgraded(_ profile: Profile) -> Profile {
        var p = profile
        if p.id == BuiltInProfiles.agentsID {
            // The agent layer used to claim T3 Code, which now has a layout of its own.
            p.bundleIDs.removeAll { $0 == "com.t3tools.t3code" }
        } else if ["t3code", "claude", "warp", "writing"].contains(p.id), p.bundleIDs != shipped(p.id)?.bundleIDs {
            // The user's own layout, under a name a built-in has since taken.
            p.id += "-own"
        }
        p.isBuiltIn = shipped(p.id) != nil
        return p
    }

    public var profiles: [Profile] {
        var byID = [String: Profile]()
        for p in own { byID[p.id] = p }
        let builtIns = BuiltInProfiles.all.map { byID[$0.id] ?? $0 }
        return builtIns + own.filter { Self.shipped($0.id) == nil }
    }

    public var ring: Ring { ownRing ?? BuiltInProfiles.ring }

    public mutating func saveRing(_ ring: Ring) {
        ownRing = ring == BuiltInProfiles.ring ? nil : ring
        write()
    }

    public mutating func resetRing() { saveRing(BuiltInProfiles.ring) }

    /// Used in any app without its own profile. A user's own "system" profile (an import, say) wins.
    package var fallback: Profile {
        profiles.last { !$0.isBuiltIn && $0.mode == .system && $0.bundleIDs.isEmpty } ?? profiles.first { $0.id == BuiltInProfiles.systemID }!
    }

    /// What Shift plus the activation key opens.
    package var agentLayer: Profile {
        profiles.last { !$0.isBuiltIn && $0.mode == .agents } ?? profiles.first { $0.id == BuiltInProfiles.agentsID }!
    }

    /// The user's own profile for an app wins over a built-in, then a built-in the user turned on
    /// for that app (one that ships with no app), then the one that ships for it.
    public func profile(for bundleID: String?) -> Profile {
        let all = profiles
        guard let bundleID else { return fallback }
        let claims = all.filter { $0.bundleIDs.contains(bundleID) }
        return claims.last { !$0.isBuiltIn } ?? claims.last { Self.shipped($0.id)?.bundleIDs.isEmpty == true } ?? claims.first ?? fallback
    }

    public mutating func save(_ profile: Profile) {
        var p = profile
        p.isBuiltIn = Self.shipped(p.id) != nil
        p.sensitivity = Self.clamped(p.sensitivity)
        if p == Self.shipped(p.id) { own.removeAll { $0.id == p.id } }
        else if let i = own.firstIndex(where: { $0.id == p.id }) { own[i] = p }
        else { own.append(p) }
        write()
    }

    public mutating func reset(_ id: String) {
        guard Self.shipped(id) != nil else { return }
        own.removeAll { $0.id == id }
        write()
    }

    /// Removes a profile of the user's own. A built-in cannot be removed, only reset.
    public mutating func delete(_ id: String) {
        own.removeAll { $0.id == id }
        write()
    }

    public func export(_ ids: [String], ring includeRing: Bool = false) throws -> Data {
        let wanted = Set(ids)
        return try Self.encode(profiles.filter { wanted.contains($0.id) }, ring: includeRing ? ring : nil)
    }

    /// Checks a file from anywhere. Nothing is saved.
    public func validateImport(_ data: Data) throws -> [Profile] { try validateShared(data).profiles }

    /// The profiles in a file, and its ring if it brings one. Nothing is saved.
    public func validateShared(_ data: Data) throws -> ProfileDocument {
        var taken = Set(profiles.map(\.id) + [Ring.listID])
        var document = try Self.decode(data)
        document.profiles = document.profiles.map { p in
            var p = p
            if p.id.isEmpty || p.id.count > 100 || taken.contains(p.id) { p.id = UUID().uuidString }
            taken.insert(p.id)
            p.isBuiltIn = false
            return p
        }
        return document
    }

    // MARK: File

    private func write() {
        guard let data = try? Self.encode(own, ring: ownRing) else { return }
        PrivateFile.write(data, to: url)
    }

    private static func shipped(_ id: String) -> Profile? { BuiltInProfiles.all.first { $0.id == id } }

    private static func encode(_ profiles: [Profile], ring: Ring?) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(ProfileDocument(profiles: profiles, ring: ring))
    }

    private static func decode(_ data: Data, allowEmpty: Bool = false, readingRing: Bool = true) throws -> ProfileDocument {
        guard data.count <= maxFileSize else { throw ProfileError("That file is larger than 512 KB, which no set of profiles needs.") }
        struct Header: Decodable { var format: String; var version: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == "swaypad.profiles" else {
            throw ProfileError("That isn’t a Swaypad profile file.")
        }
        guard header.version == ProfileDocument.currentVersion else {
            throw ProfileError(header.version > ProfileDocument.currentVersion
                ? "That file was made by a newer Swaypad. Update Swaypad, then import it again."
                : "That file uses a format this Swaypad can’t read.")
        }
        var document: ProfileDocument
        do {
            if readingRing { document = try JSONDecoder().decode(ProfileDocument.self, from: data) }
            else {
                struct Profiles: Decodable { var profiles: [Profile] }
                document = ProfileDocument(profiles: try JSONDecoder().decode(Profiles.self, from: data).profiles)
            }
        } catch let error as DecodingError {
            if let kind = unknownAction(in: data) {
                throw ProfileError("That file has a kind of action this Swaypad doesn’t know, “\(kind)”. Update Swaypad, or ask for a file without it.")
            }
            throw ProfileError(describe(error))
        }
        guard allowEmpty || !document.profiles.isEmpty || document.ring?.slots.contains(where: { $0 != nil }) == true else {
            throw ProfileError("That file has no profiles in it.")
        }
        guard document.profiles.count <= maxProfiles else { throw ProfileError("That file has more than \(maxProfiles) profiles.") }
        document.profiles = try document.profiles.map(validated)
        document.ring = try document.ring.map(validated)
        return document
    }

    static let actionKinds: Set<String> = ["keystroke", "media", "window", "screenshot", "microphone", "shortcut", "sendSelection",
                                           "shell", "openURL", "menu", "openApp", "text", "agent", "sequence"]

    /// The first action in the file that is of no kind listed above.
    private static func unknownAction(in data: Data) -> String? {
        func unknown(_ action: Any, _ depth: Int) -> String? {
            guard depth <= maxDepth + 1, let action = action as? [String: Any] else { return nil }
            if let key = action.keys.sorted().first(where: { !actionKinds.contains($0) }) { return key }
            let steps = (action["sequence"] as? [String: Any])?["_0"] as? [Any]
            return steps?.lazy.compactMap { unknown($0, depth + 1) }.first
        }
        func walk(_ value: Any) -> String? {
            if let object = value as? [String: Any] {
                if let action = object["action"], let kind = unknown(action, 0) { return kind }
                return object.keys.sorted().lazy.compactMap { walk(object[$0]!) }.first
            }
            return (value as? [Any])?.lazy.compactMap(walk).first
        }
        guard let root = try? JSONSerialization.jsonObject(with: data), let kind = walk(root) else { return nil }
        return String(String(kind.unicodeScalars.filter(Snippet.allowed)).prefix(40))
    }

    private static func describe(_ error: DecodingError) -> String {
        let (context, what): (DecodingError.Context, String) = switch error {
        case .keyNotFound(let key, let c): (c, "“\(key.stringValue)” is missing")
        case .typeMismatch(_, let c), .valueNotFound(_, let c): (c, "a value is missing or has the wrong type")
        case .dataCorrupted(let c): (c, "a value is one this version of Swaypad doesn’t know")
        @unknown default: (.init(codingPath: [], debugDescription: ""), "it is damaged")
        }
        let path = context.codingPath.map { $0.intValue.map { String($0 + 1) } ?? $0.stringValue }.joined(separator: " › ")
        return "That file can’t be used: \(what)\(path.isEmpty ? "" : " at \(path)")."
    }

    private static func clamped(_ sensitivity: Double) -> Double { sensitivity.isFinite ? min(4, max(0.25, sensitivity)) : 1 }

    private static func short(_ s: String, _ limit: Int) -> String { String(s.prefix(limit)) }

    private static func validated(_ control: Control) throws -> Control {
        var c = control
        c.label = short(c.label, 60)
        c.symbol = short(c.symbol, 100)
        try check(c.action, depth: 0)
        return c
    }

    private static func validated(_ ring: Ring) throws -> Ring {
        // The ring has no list to choose from, so a chooser would do nothing on it.
        func chooses(_ action: Action) -> Bool {
            switch action {
            case .agent(.previousPrompt), .agent(.nextPrompt), .agent(.previousFile), .agent(.nextFile),
                 .agent(.lowerEffort), .agent(.raiseEffort): true
            case .sequence(let steps): steps.contains(where: chooses)
            default: false
            }
        }
        return Ring(try ring.slots.map { slot in
            guard let control = try slot.map(validated) else { return nil }
            if chooses(control.action) { throw ProfileError("That file puts a prompt, file or effort chooser on the ring, which only works on the coding agents layout.") }
            return control
        })
    }

    /// Names are shortened. Anything that would run is refused rather than cut, so it is never changed silently.
    private static func validated(_ profile: Profile) throws -> Profile {
        var p = profile
        p.name = short(p.name, 80)
        if p.name.isEmpty { p.name = "Imported profile" }
        p.sensitivity = clamped(p.sensitivity)
        p.bundleIDs = p.bundleIDs.prefix(20).map { short($0, 200) }
        let control: (Control) throws -> Control = { try validated($0) }
        func axis(_ a: FieldAxis?) throws -> FieldAxis? {
            guard case .pair(let n, let pos)? = a else { return a }
            return .pair(negative: try n.map(control), positive: try pos.map(control))
        }
        p.centre.vertical = try axis(p.centre.vertical)
        p.centre.horizontal = try axis(p.centre.horizontal)
        for area in Area.allCases where area != .centre { p.edges[area] = try axis(p.edges[area]) }
        p.click = try p.click.map(control)
        return p
    }

    private static func check(_ action: Action, depth: Int) throws {
        func limit(_ s: String, _ n: Int, _ what: String) throws {
            if s.count > n { throw ProfileError("That file has \(what) longer than \(n) characters.") }
        }
        switch action {
        case .keystroke(let k):
            try limit(k.display, 40, "a shortcut name")
            if k.keyCode > 127 { throw ProfileError("That file has a shortcut with a key that doesn’t exist.") }
        case .shortcut(let name), .sendSelection(let name): try limit(name, 200, "a shortcut name")
        case .shell(let name, let command, let directory):
            try limit(name, 200, "a command name"); try limit(command, 4000, "a command"); try limit(directory ?? "", 1024, "a folder path")
        case .openURL(let url): try limit(url, 2000, "a link")
        case .menu(let path):
            if path.count > Self.maxMenuDepth { throw ProfileError("That file has a menu command nested too deeply.") }
            for title in path { try limit(title, 200, "a menu title") }
        case .openApp(let bundleID, let name):
            try limit(bundleID, 200, "an app identifier"); try limit(name, 200, "an app name")
            // Empty until one is chosen in the editor.
            if !bundleID.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }) {
                throw ProfileError("That file opens an app with an identifier that isn’t one.")
            }
        case .text(let snippet):
            // Empty until it is typed in the editor, which saves as it goes.
            if !snippet.isEmpty, let problem = Snippet.problem(snippet) { throw ProfileError("That file has a snippet that can’t be used. \(problem)") }
        case .sequence(let steps):
            if depth >= maxDepth || steps.count > maxSteps { throw ProfileError("That file has a sequence that is too long or too deeply nested.") }
            for step in steps { try check(step, depth: depth + 1) }
        case .media, .window, .screenshot, .microphone, .agent: break
        }
    }
}
