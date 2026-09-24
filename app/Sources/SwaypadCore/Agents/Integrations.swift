import Foundation

/// Adds Swaypad's hooks to an agent's settings and takes them out again, leaving the rest alone.
/// Codex's `notify` setting lives in config.toml, which is never opened.
///
/// No hook is put on an event where an empty reply could block or change a tool.
public struct HookInstaller {
    public let paths: EnginePaths
    public init(paths: EnginePaths) { self.paths = paths }

    private struct Hook { var event: String; var matcher: String?; var async = false; var timeout = 5 }

    private static func hooks(_ events: [String], notify: String? = nil) -> [Hook] {
        events.map { Hook(event: $0, matcher: $0 == "Notification" || $0 == "notification" ? notify : nil) }
    }

    private static let claude: [Hook] = ["SessionStart", "UserPromptSubmit", "PermissionRequest", "Notification", "PostToolUse",
                                         "PostToolUseFailure", "Stop", "StopFailure", "Interrupt", "SessionEnd"].map { event in
        Hook(event: event,
             matcher: event == "Notification" ? "permission_prompt|idle_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input" : nil,
             // SessionEnd runs while the agent waits, so it is not lost at exit.
             async: event != "SessionEnd", timeout: event == "SessionEnd" ? 1 : 5)
    }
    private static let codex: [Hook] = ["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "Interrupt", "SessionEnd"].map { event in
        Hook(event: event, matcher: nil, async: event != "SessionEnd", timeout: event == "SessionEnd" || event == "Interrupt" ? 1 : 5)
    }
    private static let grokTerminal = hooks(["SessionStart", "UserPromptSubmit", "PostToolUse", "PostToolUseFailure", "Notification", "Stop", "StopFailure", "SessionEnd"])
    /// Cursor's permission hooks block on an empty reply, so none of them is used.
    private static let grokDesktop = hooks(["sessionStart", "beforeSubmitPrompt", "stop", "sessionEnd"])
    private static let antigravity = hooks(["SessionStart", "PreInvocation", "Stop"])
    /// PascalCase names give Copilot a Claude-shaped payload. `preToolUse` fails closed, and
    /// `permissionRequest` fires before anything is on screen, so neither is used.
    private static let copilot = hooks(["SessionStart", "UserPromptSubmit", "PostToolUse", "PostToolUseFailure", "Notification", "Stop", "SessionEnd"],
                                       notify: "permission_prompt|elicitation_dialog")
    private static let droid = hooks(["SessionStart", "UserPromptSubmit", "PostToolUse", "Notification", "Stop", "SessionEnd"],
                                     notify: "permission_prompt|idle_prompt|elicitation_dialog")
    private static let kiro = hooks(["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "SessionEnd"])

    /// How each file lists its hooks.
    private enum Shape {
        /// event → [{matcher?, hooks: [{command}]}], under `key` or at the top.
        case grouped(key: String?)
        /// {version: 1, hooks: {event: [{command}]}}
        case flat
        /// Antigravity: {name: {event: [{command}]}}
        case named
        /// Kiro: {version: "v1", hooks: [{name, trigger, action: {command}}]}
        case kiro
    }

    private struct Target {
        var url: URL
        var shape: Shape
        var hooks: [Hook]
        /// A file Swaypad made and nothing else writes to, so it goes when it is emptied.
        var isOwn = false
    }

    private func targets(_ kind: AgentKind) -> [Target] {
        switch kind {
        case .claudeCode: [Target(url: paths.claudeSettings, shape: .grouped(key: "hooks"), hooks: Self.claude)]
        case .codex: [Target(url: paths.codexHooks, shape: .grouped(key: "hooks"), hooks: Self.codex)]
        case .grok: [Target(url: paths.grokHooks, shape: .grouped(key: "hooks"), hooks: Self.grokTerminal, isOwn: true),
                     Target(url: paths.cursorHooks, shape: .flat, hooks: Self.grokDesktop)]
        case .antigravity: [Target(url: paths.antigravityHooks, shape: .named, hooks: Self.antigravity)]
        case .copilot: [Target(url: paths.copilotHooks, shape: .flat, hooks: Self.copilot, isOwn: true)]
        case .droid: [Target(url: paths.droidHooks, shape: .grouped(key: nil), hooks: Self.droid)]
        case .kiro: [Target(url: paths.kiroHooks, shape: .kiro, hooks: Self.kiro, isOwn: true)]
        case .t3, .openCode: []
        }
    }

    /// The helper's path, quoted for the shell, and the agent's name.
    private func command(_ kind: AgentKind) -> String { "\(Shell.quote(paths.helper.path)) \(kind.hookArgument ?? "")" }

    private func handler(_ kind: AgentKind, _ shape: Shape, _ hook: Hook) -> JSONNode {
        var fields: [(String, JSONNode)] = []
        if case .flat = shape {} else { fields.append(("type", .string("command"))) }
        switch (kind, shape) {
        case (.claudeCode, _):
            // With args there is no shell, so the path needs no quoting.
            fields += [("command", .string(paths.helper.path)), ("args", .array([.string("claude")]))]
        case (.copilot, _):
            fields += [("type", .string("command")), ("command", .string(command(kind)))]
        default:
            fields.append(("command", .string(command(kind))))
        }
        if hook.async { fields.append(("async", .raw("true"))) }
        fields.append((kind == .copilot ? "timeoutSec" : "timeout", .raw(String(hook.timeout))))
        if kind == .copilot, let matcher = hook.matcher { fields.append(("matcher", .string(matcher))) }
        return .object(fields)
    }

    private static func isOurs(_ hook: JSONNode) -> Bool {
        guard let command = hook["command"]?.stringValue else { return false }
        // Claude: a bare path. The rest: the quoted path followed by the agent's name.
        if (command as NSString).lastPathComponent == "swaypad-hook" { return true }
        return AgentKind.allCases.compactMap(\.hookArgument).contains { command.hasSuffix("/swaypad-hook' \($0)") || command.hasSuffix("/swaypad-hook \($0)") }
    }

    private static func containsOurs(_ node: JSONNode) -> Bool {
        if isOurs(node) { return true }
        switch node {
        case .array(let items): return items.contains(where: containsOurs)
        case .object(let members): return members.contains { containsOurs($0.value) }
        case .raw: return false
        }
    }

    public func isInstalled(_ kind: AgentKind) -> Bool {
        if kind == .openCode {
            return (try? String(contentsOf: paths.openCodePlugin, encoding: .utf8))?.contains(Self.pluginMark) == true
        }
        return targets(kind).contains { target in
            guard let data = try? Data(contentsOf: target.url), let root = JSONNode(data) else { return false }
            return Self.containsOurs(root)
        }
    }

    public func install(_ kind: AgentKind) throws {
        guard kind != .t3 else { return }
        guard FileManager.default.isExecutableFile(atPath: paths.helper.path) else {
            throw ProfileError("Swaypad’s helper is missing from the app. Reinstall Swaypad, then try again.")
        }
        if kind == .openCode { return try writePlugin() }
        if kind == .droid { try checkDroid() }
        // Every file is worked out before any is written, so a refusal leaves them all alone.
        try targets(kind).map { try plan(kind, $0, adding: true) }.forEach { try $0?() }
    }

    public func remove(_ kind: AgentKind) throws {
        if kind == .openCode { return try removePlugin() }
        try targets(kind).map { try plan(kind, $0, adding: false) }.forEach { try $0?() }
    }

    /// Droid lets an event in hooks.json replace the same event in settings.json, and creating
    /// hooks.json switches off its old file. Either would silently turn off the user's own hooks.
    private func checkDroid() throws {
        let folder = paths.droidHooks.deletingLastPathComponent()
        let manager = FileManager.default
        if !manager.fileExists(atPath: paths.droidHooks.path), manager.fileExists(atPath: folder.appendingPathComponent("hooks/hooks.json").path) {
            throw ProfileError("Droid still uses hooks/hooks.json. Open /hooks in Droid and save once, then try again.")
        }
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("settings.json")) else { return }
        let text = String(decoding: data, as: UTF8.self)
        guard let settings = JSONNode(data) else {
            if text.contains("\"hooks\"") { throw ProfileError("Your Droid settings.json has hooks that Swaypad can’t read safely, so it left them alone.") }
            return
        }
        let own = (try? Data(contentsOf: paths.droidHooks)).flatMap(JSONNode.init)
        if let hooked = Self.droid.map(\.event).first(where: { settings["hooks"]?[$0] != nil && own?[$0] == nil }) {
            throw ProfileError("Your Droid settings.json has “\(hooked)” hooks that Swaypad’s would replace. Move them to hooks.json, then try again.")
        }
    }

    // MARK: Editing

    /// Takes our entries out, puts fresh ones in when `adding`, and returns the write to make, or
    /// nil when nothing changes.
    private func plan(_ kind: AgentKind, _ target: Target, adding: Bool) throws -> (() throws -> Void)? {
        let url = target.url.resolvingSymlinksInPath() // dotfile managers link these; write the real file
        let name = url.lastPathComponent
        var original: Data?
        if FileManager.default.fileExists(atPath: url.path) {
            guard let data = try? Data(contentsOf: url) else { throw ProfileError("Swaypad can’t read \(name). Check its permissions.") }
            original = data
        }
        if original == nil && !adding { return nil }
        var root = JSONNode.object([JSONNode.Member]())
        if let original, !String(decoding: original, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsed = JSONNode(original), case .object = parsed else {
                throw ProfileError("\(name) isn’t valid JSON, so Swaypad left it alone. Fix it, then try again.")
            }
            root = parsed
        }

        let added = adding ? target.hooks : []
        switch target.shape {
        case .grouped(let key):
            var events = key.map { root[$0] ?? .object([JSONNode.Member]()) } ?? root
            guard case .object(let members) = events else { throw ProfileError("The “hooks” setting in \(name) isn’t an object, so Swaypad left it alone.") }
            var removedAny = false
            for member in members {
                guard case .array(let groups) = member.value else { continue }
                var touched = false
                let kept: [JSONNode] = groups.compactMap { group in
                    guard case .array(let hooks)? = group["hooks"], hooks.contains(where: Self.isOurs) else { return group }
                    touched = true
                    let others = hooks.filter { !Self.isOurs($0) }
                    if others.isEmpty { return nil }
                    var group = group
                    group["hooks"] = .array(others)
                    return group
                }
                if touched { removedAny = true; events[member.key] = kept.isEmpty ? nil : .array(kept) }
            }
            for hook in added {
                var group: [(String, JSONNode)] = hook.matcher.map { [("matcher", .string($0))] } ?? []
                group.append(("hooks", .array([handler(kind, target.shape, hook)])))
                try Self.append(.object(group), to: &events, hook.event)
            }
            if let key {
                if case .object(let m) = events, m.isEmpty, removedAny { root[key] = nil }
                else if case .object(let m) = events, !m.isEmpty { root[key] = events }
            } else {
                root = events
            }
        case .flat:
            var events = root["hooks"] ?? .object([JSONNode.Member]())
            guard case .object(let members) = events else { throw ProfileError("The “hooks” setting in \(name) isn’t an object, so Swaypad left it alone.") }
            let removedAny = Self.strip(&events, members)
            for hook in added { try Self.append(handler(kind, target.shape, hook), to: &events, hook.event) }
            if case .object(let m) = events, m.isEmpty, removedAny { root["hooks"] = nil }
            else if case .object(let m) = events, !m.isEmpty { root["hooks"] = events }
            if adding && root["version"] == nil, case .object(let m) = root {
                root = .object([JSONNode.Member(key: "version", rawKey: "\"version\"", value: .raw("1"))] + m)
            }
        case .named:
            guard case .object(let groups) = root else { break }
            for group in groups {
                var events = group.value
                guard case .object(let members) = events, Self.strip(&events, members) else { continue }
                if case .object(let left) = events, left.isEmpty { root[group.key] = nil } else { root[group.key] = events }
            }
            if !added.isEmpty {
                var events = root["swaypad"] ?? .object([JSONNode.Member]())
                guard case .object = events else { throw ProfileError("The “swaypad” entry in \(name) isn’t an object, so Swaypad left it alone.") }
                for hook in added { try Self.append(handler(kind, target.shape, hook), to: &events, hook.event) }
                root["swaypad"] = events
            }
        case .kiro:
            guard case .array(var list) = root["hooks"] ?? .array([]) else { throw ProfileError("The “hooks” setting in \(name) isn’t a list, so Swaypad left it alone.") }
            let before = list.count
            list.removeAll { $0["action"].map(Self.isOurs) == true }
            let removedAny = list.count != before
            list += added.map { hook in
                .object([("name", .string("Swaypad \(hook.event)")), ("trigger", .string(hook.event)),
                         ("action", .object([("type", .string("command")), ("command", .string(command(kind)))])),
                         ("timeout", .raw(String(hook.timeout)))])
            }
            if adding && root["version"] == nil { root["version"] = .string("v1") }
            if !list.isEmpty { root["hooks"] = .array(list) } else if removedAny { root["hooks"] = nil }
        }

        // Unchanged content stays untouched: Codex asks for trust again when a hook definition changes.
        if let original, let before = JSONNode(original), before == root { return nil }
        if original == nil && root == .object([JSONNode.Member]()) { return nil }
        // Our own file with nothing but its version left is removed, not left behind empty.
        let empty = if case .object(let m) = root { m.allSatisfy { $0.key == "version" } } else { false }
        if target.isOwn && !adding && empty {
            return { try self.backUp(url); try FileManager.default.removeItem(at: url) }
        }
        let next = Data((root.text() + "\n").utf8)
        return { try self.write(next, to: url, replacing: original) }
    }

    /// Removes our handlers from every event's list. Says whether there were any.
    private static func strip(_ events: inout JSONNode, _ members: [JSONNode.Member]) -> Bool {
        var removedAny = false
        for member in members {
            guard case .array(let hooks) = member.value, hooks.contains(where: containsOurs) else { continue }
            // Also handles a matcher group that holds our handler.
            let others: [JSONNode] = hooks.compactMap { hook in
                if isOurs(hook) { return nil }
                guard case .array(let inner)? = hook["hooks"], inner.contains(where: isOurs) else { return hook }
                let kept = inner.filter { !isOurs($0) }
                if kept.isEmpty { return nil }
                var hook = hook
                hook["hooks"] = .array(kept)
                return hook
            }
            removedAny = true
            events[member.key] = others.isEmpty ? nil : .array(others)
        }
        return removedAny
    }

    private static func append(_ node: JSONNode, to events: inout JSONNode, _ event: String) throws {
        guard case .array(var list) = events[event] ?? .array([]) else {
            throw ProfileError("The “\(event)” hooks in that file aren’t a list, so Swaypad left it alone.")
        }
        list.append(node)
        events[event] = .array(list)
    }

    private func backUp(_ url: URL) throws {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss-SSS"
        try FileManager.default.copyItem(at: url, to: url.appendingPathExtension("swaypad-backup-\(stamp.string(from: Date()))"))
    }

    private func write(_ data: Data, to url: URL, replacing original: Data?) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let mode = (try? manager.attributesOfItem(atPath: url.path))?[.posixPermissions]
        if original != nil { try backUp(url) }
        try data.write(to: url, options: .atomic)
        try manager.setAttributes([.posixPermissions: mode ?? 0o600], ofItemAtPath: url.path)
    }

    // MARK: OpenCode

    static let pluginMark = "// Installed by Swaypad."

    /// Passes a session id, its folder and an event name to the helper, and nothing else.
    var openCodeSource: String {
        let helper = String(decoding: (try? JSONSerialization.data(withJSONObject: paths.helper.path, options: [.fragmentsAllowed, .withoutEscapingSlashes])) ?? Data(), as: UTF8.self)
        return """
        \(Self.pluginMark) Remove it from Swaypad, under Coding agents.
        // It sends Swaypad a session id, its folder and an event name. No prompts, replies or tool input.
        import { Plugin } from "@opencode/plugin"
        import { spawn } from "node:child_process"

        const events = {
          "session.execution.started": "UserPromptSubmit",
          "session.execution.succeeded": "Stop",
          "session.execution.failed": "StopFailure",
          "session.execution.interrupted": "Interrupt",
          "permission.asked": "PermissionRequest",
          "permission.replied": "PermissionResolved",
        }

        export default Plugin.define({
          id: "swaypad",
          setup(ctx) {
            const stop = new AbortController()
            void (async () => {
              for await (const event of ctx.event.subscribe({ types: Object.keys(events), signal: stop.signal })) {
                const session_id = event.data?.sessionID
                const hook_event_name = events[event.type]
                const cwd = event.location?.directory ?? ctx.location.directory
                if (!session_id || !hook_event_name) continue
                const helper = spawn(\(helper), ["opencode"], { stdio: ["pipe", "ignore", "ignore"] })
                helper.on("error", () => {})
                helper.stdin.on("error", () => {})
                helper.stdin.end(JSON.stringify({ session_id, cwd, hook_event_name }))
              }
            })().catch(() => {})
            return () => stop.abort()
          },
        })

        """
    }

    private func writePlugin() throws {
        let url = paths.openCodePlugin.resolvingSymlinksInPath()
        let original = try? Data(contentsOf: url)
        if FileManager.default.fileExists(atPath: url.path), original.map({ String(decoding: $0, as: UTF8.self).contains(Self.pluginMark) }) != true {
            throw ProfileError("There is already a swaypad.ts plugin that Swaypad didn’t write, so it was left alone.")
        }
        let next = Data(openCodeSource.utf8)
        if original != next { try write(next, to: url, replacing: original) }
    }

    private func removePlugin() throws {
        let url = paths.openCodePlugin.resolvingSymlinksInPath()
        guard let data = try? Data(contentsOf: url), String(decoding: data, as: UTF8.self).contains(Self.pluginMark) else { return }
        // A changed copy is kept as a backup.
        if data != Data(openCodeSource.utf8) { try backUp(url) }
        try FileManager.default.removeItem(at: url)
    }
}
