import Foundation

/// Every tool spells its hook payload its own way. This turns them into one spelling, and reads
/// only the fields Swaypad keeps: ids, folder, event, tool name and a notification's type.
enum HookNormalizer {
    static let sessionKeys = ["session_id", "sessionId", "conversation_id", "conversationId"]
    static let eventKeys = ["hook_event_name", "hookEventName"]
    static let directoryKeys = ["cwd", "workspaceRoot", "workspace_roots", "workspacePaths"]
    static let toolKeys = ["tool_name", "toolName"]
    static let notificationKeys = ["notification_type", "notificationType"]
    static let inputKeys = ["tool_input", "toolInput"]

    private static let events: [String: String] = [
        "sessionstart": "SessionStart", "agentspawn": "SessionStart",
        "userpromptsubmit": "UserPromptSubmit", "userpromptsubmitted": "UserPromptSubmit", "beforesubmitprompt": "UserPromptSubmit",
        "permissionrequest": "PermissionRequest", "permissionresolved": "PermissionResolved", "notification": "Notification",
        "posttooluse": "PostToolUse", "posttoolusefailure": "PostToolUseFailure", "preinvocation": "PreInvocation",
        "stop": "Stop", "agentstop": "Stop", "stopfailure": "StopFailure", "interrupt": "Interrupt", "sessionend": "SessionEnd",
    ]

    /// The name each integration's hooks pass to the helper.
    static func agent(argument: String) -> AgentKind? {
        AgentKind.allCases.first { $0.hookArgument == argument }
    }

    /// Grok Build runs Claude Code's hook file too, so who is really calling beats the argument.
    static func actual(_ agent: AgentKind, _ fields: [String: Any], environment: [String: String]) -> AgentKind {
        environment["GROK_HOOK_EVENT"] != nil || fields["cursor_version"] != nil ? .grok : agent
    }

    static func first(_ fields: [String: Any], _ keys: [String]) -> String? {
        for key in keys {
            if let s = fields[key] as? String, !s.isEmpty { return s }
            if let s = (fields[key] as? [Any])?.first as? String, !s.isEmpty { return s }
        }
        return nil
    }

    static func session(_ fields: [String: Any]) -> String? {
        // Cursor's own id is the one every one of its events carries.
        first(fields, fields["cursor_version"] != nil ? ["conversation_id"] + sessionKeys : sessionKeys)
    }

    /// The event in Claude Code's spelling, or nil for one Swaypad does not act on. A turn that
    /// ended badly is a failure or an interruption, not a finish.
    static func event(_ fields: [String: Any]) -> String? {
        guard let name = first(fields, eventKeys),
              let event = events[name.lowercased().filter { $0 != "_" && $0 != "." }] else { return nil }
        guard event == "Stop" else { return event }
        let how = first(fields, ["status", "terminationReason"])?.lowercased()
        switch how {
        case "error": return "StopFailure"
        case "aborted", "user_canceled": return "Interrupt"
        default: return event
        }
    }

    /// Whether the report came from a desktop app and not a terminal. Only this yes or no is kept.
    static func isDesktop(_ fields: [String: Any]) -> Bool {
        if fields["cursor_version"] != nil { return true }
        guard let transcript = fields["transcriptPath"] as? String else { return false }
        return transcript.contains("/.gemini/antigravity/") || transcript.contains("/.gemini/antigravity-ide/")
    }
}
