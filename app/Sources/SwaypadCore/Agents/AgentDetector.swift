import Foundation

/// Whether an agent is on this Mac, by looking for its program or its app. No shell is started, so
/// a tool installed somewhere unusual, such as under a Node version manager, is not found.
enum AgentDetector {
    static func program(_ kind: AgentKind) -> String {
        switch kind {
        case .claudeCode: "claude"
        case .codex: "codex"
        case .t3: "t3"
        case .grok: "grok"
        case .antigravity: "agy"
        case .copilot: "copilot"
        case .droid: "droid"
        case .kiro: "kiro-cli"
        case .openCode: "opencode"
        }
    }

    static func appNames(_ kind: AgentKind) -> [String] {
        switch kind {
        case .codex: ["Codex", "ChatGPT"]
        case .grok: ["Cursor", "Grok Build"]
        case .antigravity: ["Antigravity"]
        case .kiro: ["Kiro"]
        case .openCode: ["OpenCode"]
        default: []
        }
    }

    static func app(_ kind: AgentKind, folders: [URL] = [URL(fileURLWithPath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]) -> URL? {
        appNames(kind).lazy.flatMap { name in folders.map { $0.appendingPathComponent("\(name).app") } }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func installed() -> Set<AgentKind> {
        Set(AgentKind.allCases.filter { ToolLocator.find(program($0)) != nil || app($0) != nil })
    }
}
