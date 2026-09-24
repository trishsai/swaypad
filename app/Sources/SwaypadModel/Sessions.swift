import Foundation

public enum AgentKind: String, Codable, CaseIterable, Sendable {
    case claudeCode, codex, t3, grok, antigravity, copilot, droid, kiro, openCode

    public var name: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .t3: "T3 Code"
        case .grok: "Grok Build"
        case .antigravity: "Antigravity"
        case .copilot: "Copilot CLI"
        case .droid: "Droid"
        case .kiro: "Kiro"
        case .openCode: "OpenCode"
        }
    }

    /// What this agent's hooks pass to `swaypad-hook`. T3 Code has no hooks.
    package var hookArgument: String? {
        switch self {
        case .claudeCode: "claude"
        case .t3: nil
        case .openCode: "opencode"
        default: rawValue
        }
    }
}

/// Only states an integration actually reported. There is deliberately no "probably idle".
public enum AgentStatus: String, Codable, Sendable {
    case working, needsPermission, needsInput, finished, failed, unknown
    public var needsAttention: Bool { self == .needsPermission || self == .needsInput || self == .failed }
}

public struct AgentSession: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var kind: AgentKind
    public var project: String
    public var directory: String
    public var status: AgentStatus
    /// Last meaningful status line from the integration, already shortened.
    public var summary: String
    public var updatedAt: Date
    /// Name of the integration that reported this, shown to the user ("Claude Code hook").
    public var source: String
    /// Full permission request text; nil when the integration did not expose all of it.
    public var permissionDetail: String?
    public init(id: String, kind: AgentKind, project: String, directory: String, status: AgentStatus, summary: String,
                updatedAt: Date, source: String, permissionDetail: String? = nil) {
        self.id = id; self.kind = kind; self.project = project; self.directory = directory; self.status = status
        self.summary = summary; self.updatedAt = updatedAt; self.source = source; self.permissionDetail = permissionDetail
    }
}

extension AgentSession {
    /// Waiting for you first, oldest wait at the top. Then everything else, most recent first.
    public static func ordered(_ sessions: [AgentSession]) -> [AgentSession] {
        let waiting = sessions.filter(\.status.needsAttention).sorted { ($0.updatedAt, $0.id) < ($1.updatedAt, $1.id) }
        return waiting + sessions.filter { !$0.status.needsAttention }.sorted { ($0.updatedAt, $1.id) > ($1.updatedAt, $0.id) }
    }
}
