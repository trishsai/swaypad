import Foundation

/// How a message reaches an agent. Decided without side effects, so it can be tested.
/// Only documented commands are used, and nothing is ever typed into a window.
enum SendPlan: Equatable {
    /// Run quietly. `input` goes on stdin.
    case run(program: String, arguments: [String], input: String?, done: String)
    /// Run in a new Terminal window, so the reply can be read. The message, when there is one,
    /// is the last argument, and reaches the program without the shell ever reading it.
    case terminal(program: String, arguments: [String], directory: String, message: String?, done: String)
    case blocked(String)

    static func send(_ message: String, to entry: SessionStore.Entry) -> SendPlan {
        let s = entry.session
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .blocked("This prompt is empty.") }
        guard HookIntake.isValidID(s.id) else { return .blocked("This session has an id Swaypad won’t pass to a command.") }
        // Anything sent now could be taken as the answer.
        if s.status == .needsPermission { return .blocked("That session is asking for permission. Answer it there first.") }
        if s.status == .needsInput { return .blocked("That session is waiting for your answer, so this would be taken as the answer. Answer it there first.") }
        func terminal(_ program: String, _ arguments: [String]) -> SendPlan {
            guard folderExists(s.directory) else { return .blocked("That session’s project folder no longer exists.") }
            if text.hasPrefix("-") { return .blocked("A message starting with - would be read as an option. Change how it starts.") }
            return .terminal(program: program, arguments: arguments, directory: s.directory, message: text, done: "Sent in a new Terminal window.")
        }
        let openElsewhere = SendPlan.blocked("That session is open in a terminal, so Swaypad can’t type into it.")
        switch s.kind {
        case .codex:
            return .run(program: "codex", arguments: ["queue", "--thread", s.id, "--message=\(text)"], input: nil,
                        done: "Queued. Codex delivers it as that session’s next turn.")
        case .t3:
            return .run(program: "t3", arguments: ["thread", "send", s.id, "-"], input: text, done: "Sent to the T3 Code thread.")
        case .claudeCode:
            // Documented for a session in the background, and for one that has ended.
            guard !entry.mayBeOpen || entry.background == true else { return openElsewhere }
            if text.hasPrefix("/") || text.hasPrefix("!") { return .blocked("Claude Code doesn’t send a message starting with / or !.") }
            if isOneWord(text) { return .blocked("Claude Code could read a single word as a command. Add another word.") }
            return terminal("claude", ["--resume", s.id])
        case .grok, .copilot, .droid:
            if entry.desktop == true { return .blocked("A desktop chat can’t be sent to from outside.") }
            guard entry.ended else { return openElsewhere }
            return switch s.kind {
            case .grok: terminal("grok", ["-r", s.id, "-p"])
            case .copilot: terminal("copilot", ["--session-id", s.id, "-p"])
            default: terminal("droid", ["exec", "-s", s.id])
            }
        case .antigravity:
            return .blocked("Antigravity doesn’t report whether a conversation is still open, so Swaypad won’t send into it.")
        case .kiro: return .blocked("Kiro doesn’t document sending a message into a saved session.")
        case .openCode: return .blocked("Swaypad can’t send into an OpenCode session.")
        }
    }

    /// A new session in `directory`, opening with `message` when there is one.
    static func start(_ settings: NewSessionSettings, message: String? = nil, in directory: String) -> SendPlan {
        let text = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        if text?.isEmpty == true { return .blocked("This prompt is empty.") }
        guard folderExists(directory) else { return .blocked("That project folder no longer exists.") }
        let kind = settings.kind, name = kind.name
        let model = settings.model.flatMap { $0.isEmpty ? nil : $0 }, effort = settings.effort.flatMap { $0.isEmpty ? nil : $0 }
        if [model, effort].contains(where: { $0?.hasPrefix("-") == true }) { return .blocked("The saved model or effort starts with -. Change it in settings.") }
        if model != nil && (kind == .droid || kind == .openCode) {
            return .blocked("\(name) doesn’t document choosing a model when it starts. Clear the model in settings.")
        }
        if let effort {
            let levels = NewSessionSettings.efforts(for: kind, model: model)
            if kind == .t3 && levels.isEmpty { return .blocked("T3 Code needs a provider/model in settings before an effort can be set.") }
            if kind == .droid || kind == .kiro || kind == .openCode {
                return .blocked("\(name) doesn’t document an effort setting when it starts. Clear the effort in settings.")
            }
            if !levels.isEmpty && !levels.contains(effort) {
                return .blocked("\(name) doesn’t take the effort “\(effort)”. Its levels are \(levels.joined(separator: ", ")).")
            }
        }
        func options(_ pairs: (String, String?)...) -> [String] { pairs.flatMap { flag, value in value.map { [flag, $0] } ?? [] } }
        /// `flag` goes before the message, and only when there is one.
        func terminal(_ program: String, _ arguments: [String], flag: String? = nil) -> SendPlan {
            if let text, text.hasPrefix("-") || text.hasPrefix("/") || text.hasPrefix("!") { return .blocked("A new session can’t start with a message beginning -, / or !.") }
            if let text, isOneWord(text) { return .blocked("A single word could be read as a command. Add another word.") }
            return .terminal(program: program, arguments: arguments + (text == nil ? [] : flag.map { [$0] } ?? []), directory: directory,
                             message: text, done: "Started a session in a new Terminal window.")
        }
        /// For tools that don't document taking a first message.
        func bare(_ program: String, _ arguments: [String]) -> SendPlan {
            text == nil ? terminal(program, arguments) : .blocked("\(name) doesn’t document starting a session with a message.")
        }
        switch kind {
        case .claudeCode: return terminal("claude", options(("--model", model), ("--effort", effort)))
        case .codex: return terminal("codex", options(("-C", directory), ("-m", model), ("-c", effort.map { "model_reasoning_effort=\($0)" })))
        case .antigravity: return terminal("agy", options(("--model", model), ("--effort", effort)), flag: "-i")
        case .grok: return bare("grok", options(("--cwd", directory), ("-m", model), ("--effort", effort)))
        case .copilot: return bare("copilot", options(("--model", model), ("--effort", effort)))
        case .droid: return bare("droid", [])
        case .kiro: return bare("kiro-cli", ["chat"] + options(("--model", model)))
        case .openCode: return bare("opencode", [])
        case .t3:
            guard let text else { return .blocked("T3 Code starts a thread only with a first message. Use a new-session prompt instead.") }
            var arguments = ["thread", "start", directory, "-"]
            if let model {
                // T3 Code takes a model only together with its provider.
                let parts = model.split(separator: "/", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return .blocked("Write the T3 Code model as provider/model in settings.") }
                arguments += ["--provider", parts[0], "--model", parts[1]]
                if let effort { arguments += ["--option", "\(parts[0].lowercased().contains("codex") ? "reasoningEffort" : "effort")=\(effort)"] }
            }
            return .run(program: "t3", arguments: arguments, input: text, done: "Started a T3 Code thread.")
        }
    }

    /// The script for `terminal`. The message is read from a private file into one argument.
    static func script(program: String, arguments: [String], directory: String, messageFile: String?) -> String {
        var lines = ["#!/bin/zsh -il", "rm -f -- \"$0\""]
        if let messageFile {
            lines.append("message=\"$(< \(Shell.quote(messageFile)))\"")
            lines.append("rm -f -- \(Shell.quote(messageFile))")
        }
        lines.append("cd -- \(Shell.quote(directory)) || exit 1")
        lines.append("exec " + ([program] + arguments).map(Shell.quote).joined(separator: " ") + (messageFile == nil ? "" : " \"$message\""))
        return lines.joined(separator: "\n") + "\n"
    }

    private static func isOneWord(_ text: String) -> Bool { !text.contains { $0.isWhitespace } }

    private static func folderExists(_ directory: String) -> Bool {
        var isFolder: ObjCBool = false
        return HookIntake.isValidDirectory(directory) && FileManager.default.fileExists(atPath: directory, isDirectory: &isFolder) && isFolder.boolValue
    }
}

extension SessionStore.Entry {
    /// Whether the session might still be running somewhere. The list may miss one, so one a hook
    /// last saw busy or waiting counts as open too.
    var mayBeOpen: Bool {
        let busy = !ended && (session.status == .working || session.status == .needsPermission || session.status == .needsInput)
        return alive == true || busy || (alive == nil && !ended)
    }
}
