import Foundation

/// Adds Swaypad's hooks to an agent's settings and takes them out again, leaving the rest alone.
/// Codex's `notify` setting lives in config.toml, which is never opened.
public struct HookInstaller {
    public let paths: EnginePaths
    public init(paths: EnginePaths) { self.paths = paths }

    private struct Hook { var event: String; var matcher: String?; var async: Bool; var timeout: Int }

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

    private func file(_ kind: AgentKind) -> URL? {
        switch kind { case .claudeCode: paths.claudeSettings; case .codex: paths.codexHooks; case .t3: nil }
    }

    private func entry(_ kind: AgentKind, _ hook: Hook) -> JSONNode {
        var fields: [(String, JSONNode)] = [("type", .string("command"))]
        if kind == .claudeCode {
            // With args there is no shell, so the path needs no quoting.
            fields += [("command", .string(paths.helper.path)), ("args", .array([.string("claude")]))]
        } else {
            fields.append(("command", .string("\(Shell.quote(paths.helper.path)) codex")))
        }
        if hook.async { fields.append(("async", .raw("true"))) }
        fields.append(("timeout", .raw(String(hook.timeout))))
        var group: [(String, JSONNode)] = hook.matcher.map { [("matcher", .string($0))] } ?? []
        group.append(("hooks", .array([.object(fields)])))
        return .object(group)
    }

    private static func isOurs(_ hook: JSONNode) -> Bool {
        guard let command = hook["command"]?.stringValue else { return false }
        // Claude: a bare path. Codex: the quoted path followed by the agent's name.
        return (command as NSString).lastPathComponent == "swaypad-hook" || command.hasSuffix("/swaypad-hook' codex") || command.hasSuffix("/swaypad-hook codex")
    }

    public func isInstalled(_ kind: AgentKind) -> Bool {
        guard let url = file(kind), let data = try? Data(contentsOf: url), let root = JSONNode(data), case .object(let events)? = root["hooks"] else { return false }
        return events.contains { member in
            guard case .array(let groups) = member.value else { return false }
            return groups.contains { group in
                if case .array(let hooks)? = group["hooks"] { return hooks.contains(where: Self.isOurs) }
                return false
            }
        }
    }

    public func install(_ kind: AgentKind) throws {
        guard FileManager.default.isExecutableFile(atPath: paths.helper.path) else {
            throw ProfileError("Swaypad’s helper is missing from the app. Reinstall Swaypad, then try again.")
        }
        try edit(kind) { events in
            for hook in kind == .claudeCode ? Self.claude : Self.codex {
                guard case .array(var groups) = events[hook.event] ?? .array([]) else {
                    throw ProfileError("The “\(hook.event)” hooks in that file aren’t a list, so Swaypad left it alone.")
                }
                groups.append(entry(kind, hook))
                events[hook.event] = .array(groups)
            }
        }
    }

    public func remove(_ kind: AgentKind) throws { try edit(kind) { _ in } }

    /// Takes our entries out, lets `add` put fresh ones in, and writes only if something changed.
    private func edit(_ kind: AgentKind, _ add: (inout JSONNode) throws -> Void) throws {
        guard var url = file(kind) else { return }
        url = url.resolvingSymlinksInPath() // dotfile managers link these; write the real file
        let name = url.lastPathComponent
        var original: Data?
        if FileManager.default.fileExists(atPath: url.path) {
            guard let data = try? Data(contentsOf: url) else { throw ProfileError("Swaypad can’t read \(name). Check its permissions.") }
            original = data
        }
        var root = JSONNode.object([JSONNode.Member]())
        if let original, !String(decoding: original, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsed = JSONNode(original), case .object = parsed else {
                throw ProfileError("\(name) isn’t valid JSON, so Swaypad left it alone. Fix it, then try again.")
            }
            root = parsed
        }
        var events = root["hooks"] ?? .object([JSONNode.Member]())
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
        try add(&events)
        if case .object(let m) = events, m.isEmpty, removedAny { root["hooks"] = nil }
        else if case .object(let m) = events, !m.isEmpty { root["hooks"] = events }

        let next = Data((root.text() + "\n").utf8)
        // Unchanged content stays untouched: Codex asks for trust again when a hook definition changes.
        if let original, let before = JSONNode(original), before == root { return }
        if original == nil && root == .object([JSONNode.Member]()) { return }
        try write(next, to: url, replacing: original)
    }

    private func write(_ data: Data, to url: URL, replacing original: Data?) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let mode = (try? manager.attributesOfItem(atPath: url.path))?[.posixPermissions]
        if original != nil {
            let stamp = DateFormatter()
            stamp.locale = Locale(identifier: "en_US_POSIX")
            stamp.dateFormat = "yyyyMMdd-HHmmss-SSS"
            try manager.copyItem(at: url, to: url.appendingPathExtension("swaypad-backup-\(stamp.string(from: Date()))"))
        }
        try data.write(to: url, options: .atomic)
        try manager.setAttributes([.posixPermissions: mode ?? 0o600], ofItemAtPath: url.path)
    }
}
