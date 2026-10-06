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
    /// Set when the saved file could not be read.
    public private(set) var notice: String?

    /// `readOnly` leaves a damaged file where it is, for anything that only looks.
    public init(url: URL, readOnly: Bool = false) {
        self.url = url
        guard let data = try? Data(contentsOf: url) else { return }
        do {
            // Our own file is empty once every change has been undone. That is not damage.
            own = try Self.decode(data, allowEmpty: true).map(Self.upgraded)
        } catch {
            if readOnly { notice = "The saved profiles could not be read."; return }
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = url.deletingLastPathComponent().appendingPathComponent("profiles.damaged-\(stamp).json")
            let kept = (try? FileManager.default.moveItem(at: url, to: backup)) != nil
            notice = "Your saved profiles could not be read, so Swaypad started with the built-in ones."
                + (kept ? " The old file is kept as \(backup.lastPathComponent)." : "")
        }
    }

    /// A layout saved by an earlier Swaypad, brought up to date as it is read.
    private static func upgraded(_ profile: Profile) -> Profile {
        var p = profile
        if p.id == BuiltInProfiles.agentsID {
            // The agent layer used to claim T3 Code, which now has a layout of its own.
            p.bundleIDs.removeAll { $0 == "com.t3tools.t3code" }
        } else if ["t3code", "claude", "warp"].contains(p.id), p.bundleIDs != shipped(p.id)?.bundleIDs {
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

    public func export(_ ids: [String]) throws -> Data {
        let wanted = Set(ids)
        return try Self.encode(profiles.filter { wanted.contains($0.id) })
    }

    /// Checks a file from anywhere. Nothing is saved.
    public func validateImport(_ data: Data) throws -> [Profile] {
        var taken = Set(profiles.map(\.id))
        return try Self.decode(data).map { p in
            var p = p
            if p.id.isEmpty || p.id.count > 100 || taken.contains(p.id) { p.id = UUID().uuidString }
            taken.insert(p.id)
            p.isBuiltIn = false
            return p
        }
    }

    // MARK: File

    private func write() {
        guard let data = try? Self.encode(own) else { return }
        PrivateFile.write(data, to: url)
    }

    private static func shipped(_ id: String) -> Profile? { BuiltInProfiles.all.first { $0.id == id } }

    private static func encode(_ profiles: [Profile]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(ProfileDocument(profiles: profiles))
    }

    private static func decode(_ data: Data, allowEmpty: Bool = false) throws -> [Profile] {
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
        let document: ProfileDocument
        do { document = try JSONDecoder().decode(ProfileDocument.self, from: data) }
        catch let error as DecodingError { throw ProfileError(describe(error)) }
        guard allowEmpty || !document.profiles.isEmpty else { throw ProfileError("That file has no profiles in it.") }
        guard document.profiles.count <= maxProfiles else { throw ProfileError("That file has more than \(maxProfiles) profiles.") }
        return try document.profiles.map(validated)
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

    /// Names are shortened. Anything that would run is refused rather than cut, so it is never changed silently.
    private static func validated(_ profile: Profile) throws -> Profile {
        var p = profile
        p.name = short(p.name, 80)
        if p.name.isEmpty { p.name = "Imported profile" }
        p.sensitivity = clamped(p.sensitivity)
        p.bundleIDs = p.bundleIDs.prefix(20).map { short($0, 200) }
        func control(_ c: Control) throws -> Control {
            var c = c
            c.label = short(c.label, 60)
            c.symbol = short(c.symbol, 100)
            try check(c.action, depth: 0)
            return c
        }
        func axis(_ a: FieldAxis?) throws -> FieldAxis? {
            guard case .pair(let n, let pos)? = a else { return a }
            return .pair(negative: try n.map(control), positive: try pos.map(control))
        }
        p.centre = Field(vertical: try axis(p.centre.vertical), horizontal: try axis(p.centre.horizontal))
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
        case .sequence(let steps):
            if depth >= maxDepth || steps.count > maxSteps { throw ProfileError("That file has a sequence that is too long or too deeply nested.") }
            for step in steps { try check(step, depth: depth + 1) }
        case .media, .window, .screenshot, .microphone, .agent: break
        }
    }
}
