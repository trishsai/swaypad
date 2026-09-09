import Foundation

/// The only fields of a hook payload that are ever kept. Prompts, replies, transcripts, command
/// output and errors are never read out of it.
public struct HookRecord: Codable, Equatable, Sendable {
    public var agent: AgentKind
    public var event: String
    public var session: String
    public var directory: String
    public var date: Date
    public var notification: String?
    public var tool: String?
}

/// A permission request waiting for an answer. Lives in its own private file until resolved.
public struct PendingPermission: Codable, Equatable, Sendable {
    public var tool: String
    /// The complete request, or nil when it could not be kept whole.
    public var detail: String?
}

public enum HookIntake {
    public static let maxInput = 4 << 20
    static let maxDetail = 64 * 1024, maxInbox = 2 << 20
    static let events: Set<String> = ["SessionStart", "UserPromptSubmit", "PermissionRequest", "Notification", "PostToolUse",
                                      "PostToolUseFailure", "Stop", "StopFailure", "Interrupt", "SessionEnd"]

    /// What one hook run does: note the event, and keep or drop the permission request.
    public static func record(agent: AgentKind, input: Data, truncated: Bool, support: URL, now: Date = Date()) {
        guard let (record, pending) = parse(agent: agent, input: input, truncated: truncated, now: now) else { return }
        PrivateFile.makeDirectory(support)
        let file = pendingFile(support.appendingPathComponent("pending"), agent, record.session)
        switch record.event {
        case "PermissionRequest":
            if let pending, let data = try? JSONEncoder().encode(pending) { PrivateFile.write(data, to: file) }
        case "PostToolUse", "PostToolUseFailure":
            // Another tool finishing says nothing about the one still waiting.
            if readPending(file)?.tool == record.tool { unlink(file.path) }
        case "Notification": break
        default: unlink(file.path)
        }
        append(record, to: support.appendingPathComponent("inbox.jsonl"))
    }

    static func parse(agent: AgentKind, input: Data, truncated: Bool, now: Date) -> (HookRecord, PendingPermission?)? {
        let object = (truncated || input.count > maxInput) ? nil : (try? JSONSerialization.jsonObject(with: input)) as? [String: Any]
        // A cut-off payload still says which session it was; it just cannot show a request.
        let fields = object ?? (truncated || input.count > maxInput ? leading(input) : nil)
        guard let fields,
              let event = fields["hook_event_name"] as? String, events.contains(event),
              let session = fields["session_id"] as? String, isValidID(session),
              let directory = fields["cwd"] as? String, isValidDirectory(directory) else { return nil }
        var record = HookRecord(agent: agent, event: event, session: session, directory: directory, date: now)
        record.tool = (fields["tool_name"] as? String).flatMap { isToolName($0) ? $0 : nil }
        if event == "Notification" { record.notification = (fields["notification_type"] as? String).map { String($0.prefix(60)) } }
        var pending: PendingPermission?
        if event == "PermissionRequest" {
            let tool = record.tool ?? "a tool"
            pending = PendingPermission(tool: tool, detail: object.flatMap { detail(tool: tool, input: $0["tool_input"]) })
        }
        return (record, pending)
    }

    /// The whole request as readable text, or nil. Never a shortened one.
    static func detail(tool: String, input: Any?) -> String? {
        guard let input = input as? [String: Any], !input.isEmpty else { return nil }
        var parts = [tool]
        for key in input.keys.sorted(by: { ($0 == "command" ? "" : $0) < ($1 == "command" ? "" : $1) }) {
            let value = input[key]!
            if let text = value as? String { parts.append("\(key):\n\(text)") }
            else if let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys, .prettyPrinted, .withoutEscapingSlashes]) {
                parts.append("\(key):\n\(String(decoding: data, as: UTF8.self))")
            } else { return nil }
        }
        let text = visible(parts.joined(separator: "\n\n"))
        return text.utf8.count <= maxDetail ? text : nil
    }

    /// Invisible and reordering characters are spelled out, so a request cannot look like something else.
    static func visible(_ text: String) -> String {
        var out = ""
        for s in text.unicodeScalars {
            switch s.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator:
                if s == "\n" || s == "\t" { out.unicodeScalars.append(s) }
                else { out += "⟨U+\(String(format: "%04X", s.value))⟩" }
            default: out.unicodeScalars.append(s)
            }
        }
        return out
    }

    /// Top-level strings that come before the tool input or prompt in a payload too big to parse.
    private static func leading(_ input: Data) -> [String: Any]? {
        var head = String(decoding: input.prefix(16 * 1024), as: UTF8.self)
        for marker in ["\"tool_input\"", "\"prompt\"", "\"last_assistant_message\""] {
            if let r = head.range(of: marker) { head = String(head[..<r.lowerBound]) }
        }
        var found = [String: Any]()
        for key in ["session_id", "cwd", "hook_event_name", "notification_type", "tool_name"] {
            let pattern = "\"\(key)\"\\s*:\\s*\"(?:[^\"\\\\]|\\\\.)*\""
            guard let r = head.range(of: pattern, options: .regularExpression),
                  let object = (try? JSONSerialization.jsonObject(with: Data("{\(head[r])}".utf8))) as? [String: Any] else { continue }
            found[key] = object[key]
        }
        return found
    }

    /// Session ids end up in file names and command lines.
    public static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 128 && !id.hasPrefix("-") && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    public static func isValidDirectory(_ path: String) -> Bool {
        path.hasPrefix("/") && path.utf8.count <= 1024 && !path.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    private static func isToolName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 100 && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_-.:".contains($0)) }
    }

    // MARK: Files

    static func pendingFile(_ folder: URL, _ agent: AgentKind, _ session: String) -> URL {
        folder.appendingPathComponent("\(agent.rawValue)-\(session).json")
    }

    static func readPending(_ file: URL) -> PendingPermission? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PendingPermission.self, from: $0) }
    }

    static func append(_ record: HookRecord, to inbox: URL) {
        guard var line = try? JSONEncoder().encode(record) else { return }
        line.append(0x0A)
        locked(inbox) { fd in
            var info = stat()
            if fstat(fd, &info) == 0, info.st_size > maxInbox { ftruncate(fd, 0) }
            line.withUnsafeBytes { _ = write(fd, $0.baseAddress, $0.count) }
        }
    }

    /// Takes everything out of the inbox.
    public static func drain(_ inbox: URL) -> [HookRecord] {
        var data = Data()
        locked(inbox) { fd in
            var chunk = [UInt8](repeating: 0, count: 1 << 16)
            lseek(fd, 0, SEEK_SET)
            while true {
                let n = read(fd, &chunk, chunk.count)
                if n <= 0 || data.count > maxInbox * 2 { break }
                data.append(contentsOf: chunk[0..<n])
            }
            // Truncating an empty file would wake the watcher that called this, forever.
            if !data.isEmpty { ftruncate(fd, 0) }
        }
        return data.split(separator: 0x0A).compactMap { try? JSONDecoder().decode(HookRecord.self, from: Data($0)) }
    }

    private static func locked(_ url: URL, _ body: (Int32) -> Void) {
        let fd = open(url.path, O_RDWR | O_APPEND | O_CREAT | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { return }
        defer { close(fd) }
        fchmod(fd, 0o600)
        guard flock(fd, LOCK_EX) == 0 else { return }
        defer { flock(fd, LOCK_UN) }
        body(fd)
    }
}
