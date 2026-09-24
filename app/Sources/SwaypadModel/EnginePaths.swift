import Foundation

/// Every file Swaypad touches, derived from a home folder that tests replace.
public struct EnginePaths: Sendable {
    public var home: URL
    /// The `swaypad-hook` binary that agent integrations run.
    public var helper: URL
    public init(home: URL, helper: URL) { self.home = home; self.helper = helper }

    public static var live: EnginePaths {
        let bundled = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/swaypad-hook")
        let sibling = (Bundle.main.executableURL ?? Bundle.main.bundleURL).deletingLastPathComponent().appendingPathComponent("swaypad-hook")
        return EnginePaths(home: FileManager.default.homeDirectoryForCurrentUser,
                           helper: FileManager.default.fileExists(atPath: bundled.path) ? bundled : sibling)
    }

    public var support: URL { home.appendingPathComponent("Library/Application Support/Swaypad") }
    public var profiles: URL { support.appendingPathComponent("profiles.json") }
    public var prompts: URL { support.appendingPathComponent("prompts.json") }
    public var proposals: URL { support.appendingPathComponent("proposals") }
    public var inbox: URL { support.appendingPathComponent("inbox.jsonl") }
    public var pending: URL { support.appendingPathComponent("pending") }
    public var sessions: URL { support.appendingPathComponent("sessions.json") }
    public var temporary: URL { support.appendingPathComponent("tmp") }
    public var logs: URL { support.appendingPathComponent("logs") }
    public var claudeSettings: URL { home.appendingPathComponent(".claude/settings.json") }
    public var codexHooks: URL { home.appendingPathComponent(".codex/hooks.json") }
    public var grokHooks: URL { home.appendingPathComponent(".grok/hooks/swaypad.json") }
    public var cursorHooks: URL { home.appendingPathComponent(".cursor/hooks.json") }
    public var antigravityHooks: URL { home.appendingPathComponent(".gemini/config/hooks.json") }
    public var copilotHooks: URL { home.appendingPathComponent(".copilot/hooks/swaypad.json") }
    public var droidHooks: URL { home.appendingPathComponent(".factory/hooks.json") }
    public var kiroHooks: URL { home.appendingPathComponent(".kiro/hooks/swaypad.json") }
    public var openCodePlugin: URL { home.appendingPathComponent(".config/opencode/plugins/swaypad.ts") }
}
