import Foundation

/// A message the user wrote in Swaypad, ready to send to an agent.
public struct SavedPrompt: Identifiable, Codable, Hashable, Sendable {
    public enum Target: String, Codable, CaseIterable, Sendable {
        /// The session selected on the guide.
        case selected
        /// A new session in that session's folder.
        case newSession
    }
    public var id: String
    public var title: String
    /// `{selection}` is replaced with the text selected when the key went down.
    public var text: String
    public var target: Target
    public init(id: String = UUID().uuidString, title: String, text: String, target: Target = .selected) {
        self.id = id; self.title = title; self.text = text; self.target = target
    }

    public static let selectionMark = "{selection}"

    /// Without the characters that show nothing or reorder what is shown: hidden instructions copied
    /// from a page must not travel inside a message that looks harmless. Emoji joiners stay.
    static func visible(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { s in
            if s == "\n" || s == "\t" || s == "\u{200D}" || s == "\u{200C}" { return true }
            switch s.properties.generalCategory { case .control, .format, .privateUse, .unassigned: return false; default: return true }
        }))
    }

    public static let defaults: [SavedPrompt] = [
        SavedPrompt(id: "keep-going", title: "Keep going", text: "Keep going."),
        SavedPrompt(id: "run-tests", title: "Run the tests", text: "Run the tests and fix what fails."),
        SavedPrompt(id: "explain", title: "Explain the changes", text: "Explain what you changed and why."),
        SavedPrompt(id: "review", title: "Review for bugs", text: "Review this diff for bugs."),
        SavedPrompt(id: "commit", title: "Commit", text: "Commit this with a clear message."),
        SavedPrompt(id: "selection", title: "Look at the selection", text: "Look at this: {selection}"),
    ]
}

/// The prompt a click would send now, exactly as it would be sent, and where to.
public struct DeckState: Equatable, Sendable {
    public var index: Int
    public var count: Int
    public var title: String
    /// The whole message, with the selection already in it.
    public var text: String
    public var targetName: String
    public var targetKind: AgentKind?
    /// Why a click would not send it. nil when it would.
    public var blockedReason: String?
    public init(index: Int, count: Int, title: String, text: String, targetName: String, targetKind: AgentKind?, blockedReason: String? = nil) {
        self.index = index; self.count = count; self.title = title; self.text = text
        self.targetName = targetName; self.targetKind = targetKind; self.blockedReason = blockedReason
    }
}

/// What to start when a new session is asked for.
public struct NewSessionSettings: Codable, Equatable, Sendable {
    public var kind: AgentKind
    /// nil leaves the tool's own default.
    public var model: String?
    public var effort: String?
    public init(kind: AgentKind = .claudeCode, model: String? = nil, effort: String? = nil) {
        self.kind = kind; self.model = model; self.effort = effort
    }

    /// The effort levels that tool documents, lowest first. Empty when it lists none. T3 Code's
    /// depend on the provider in a `provider/model` name.
    public static func efforts(for kind: AgentKind, model: String? = nil) -> [String] {
        let wide = ["low", "medium", "high", "xhigh", "max"], codex = ["low", "medium", "high"]
        switch kind {
        case .claudeCode, .copilot: return wide
        case .codex: return codex
        case .antigravity: return ["none"] + wide
        case .t3:
            guard let provider = model?.split(separator: "/").first, model?.contains("/") == true else { return [] }
            return provider.lowercased().contains("codex") ? codex : wide
        case .grok, .droid, .kiro, .openCode: return []
        }
    }
}

/// The user's prompts, in their own private file. Nothing from an agent is ever put here.
struct PromptStore {
    static let limit = 40, titleLimit = 60, textLimit = 4000, maxFileSize = 512 * 1024

    let url: URL

    func load() -> [SavedPrompt] {
        guard let data = try? Data(contentsOf: url) else { return SavedPrompt.defaults }
        if data.count <= Self.maxFileSize, let saved = try? JSONDecoder().decode([SavedPrompt].self, from: data) { return Self.trimmed(saved) }
        // Kept aside, so writing the defaults later loses nothing.
        let backup = url.deletingLastPathComponent().appendingPathComponent("prompts.damaged-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: url, to: backup)
        return SavedPrompt.defaults
    }

    func save(_ prompts: [SavedPrompt]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if let data = try? encoder.encode(prompts) { PrivateFile.write(data, to: url) }
    }

    static func trimmed(_ prompts: [SavedPrompt]) -> [SavedPrompt] {
        var seen = Set<String>()
        return prompts.prefix(limit).map { p in
            var p = p
            p.title = String(p.title.prefix(titleLimit))
            p.text = String(p.text.prefix(textLimit))
            if p.id.isEmpty || !seen.insert(p.id).inserted { p.id = UUID().uuidString; seen.insert(p.id) }
            return p
        }
    }
}
