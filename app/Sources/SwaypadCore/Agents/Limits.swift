import Foundation

/// How much of one usage limit is left, as the tool last said.
public struct AgentLimit: Identifiable, Hashable, Sendable {
    public var id: String { "\(kind.rawValue)/\(name ?? "")/\(window)" }
    public var kind: AgentKind
    /// The group of models it covers, when the tool splits them.
    public var name: String?
    /// "5 hours", "week".
    public var window: String
    /// 0...1.
    public var remaining: Double
    public var resetsAt: Date?
    public var readAt: Date
    public init(kind: AgentKind, name: String? = nil, window: String, remaining: Double, resetsAt: Date?, readAt: Date) {
        self.kind = kind; self.name = name; self.window = window; self.remaining = remaining; self.resetsAt = resetsAt; self.readAt = readAt
    }
}

/// Reading limits from the two tools that offer a documented way. Claude Code gives them only to
/// its status line, which holds one command, so Swaypad leaves that alone.
enum Limits {
    static let age: TimeInterval = 300, timeout: TimeInterval = 8

    /// `codex app-server`: say hello, then ask. It answers only while stdin stays open.
    static let codexRequest = Data("""
        {"method":"initialize","id":0,"params":{"clientInfo":{"name":"swaypad","title":"Swaypad","version":"0.2.0"}}}
        {"method":"initialized"}
        {"method":"account/rateLimits/read","id":1}

        """.utf8)

    private struct CodexReply: Decodable {
        struct Result: Decodable { var rateLimits: Snapshot }
        struct Snapshot: Decodable { var primary, secondary: Window? }
        struct Window: Decodable { var usedPercent: Double; var windowDurationMins: Int?; var resetsAt: Double? }
        var id: Int?
        var result: Result?
    }

    private static func codexReply(_ output: Data) -> CodexReply.Result? {
        output.split(separator: 0x0A).lazy.compactMap { try? JSONDecoder().decode(CodexReply.self, from: Data($0)) }
            .first { $0.id == 1 && $0.result != nil }?.result
    }
    @Sendable static func codexAnswered(_ output: Data) -> Bool {
        output.split(separator: 0x0A).contains { (try? JSONDecoder().decode(CodexReply.self, from: Data($0)))?.id == 1 }
    }

    static func codex(_ output: Data, now: Date) -> [AgentLimit] {
        guard let limits = codexReply(output)?.rateLimits else { return [] }
        return [limits.primary, limits.secondary].compactMap { window in
            window.map {
                AgentLimit(kind: .codex, window: name(minutes: $0.windowDurationMins), remaining: fraction(1 - $0.usedPercent / 100),
                           resetsAt: $0.resetsAt.map { Date(timeIntervalSince1970: $0) }, readAt: now)
            }
        }
    }

    /// `agy usage --json`. Anything printed before the object is skipped.
    private struct AgyReply: Decodable {
        struct Command: Decodable { var data: Body }
        struct Body: Decodable { var groups: [Group] }
        struct Group: Decodable { var name: String?; var buckets: [Bucket] }
        struct Bucket: Decodable { var window: String; var remaining_fraction: Double?; var reset_time: String? }
        var command: Command
    }
    private static func agyReply(_ output: Data) -> AgyReply? {
        guard let start = output.firstIndex(of: UInt8(ascii: "{")) else { return nil }
        return try? JSONDecoder().decode(AgyReply.self, from: Data(output[start...]))
    }
    @Sendable static func agyAnswered(_ output: Data) -> Bool { agyReply(output) != nil }

    static func agy(_ output: Data, now: Date) -> [AgentLimit] {
        let precise = ISO8601DateFormatter(), plain = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return (agyReply(output)?.command.data.groups ?? []).flatMap { group in
            group.buckets.compactMap { bucket in
                guard let left = bucket.remaining_fraction else { return nil }
                let window = switch bucket.window { case "5h": "5 hours"; case "weekly": "week"; default: String(bucket.window.prefix(20)) }
                return AgentLimit(kind: .antigravity, name: group.name.map { String($0.prefix(60)) }, window: window, remaining: fraction(left),
                                  resetsAt: bucket.reset_time.flatMap { precise.date(from: $0) ?? plain.date(from: $0) }, readAt: now)
            }
        }
    }

    private static func fraction(_ value: Double) -> Double { value.isFinite ? min(1, max(0, value)) : 0 }

    static func name(minutes: Int?) -> String {
        guard let minutes, minutes > 0 else { return "current period" }
        if minutes == 7 * 24 * 60 { return "week" }
        if minutes % (24 * 60) == 0 { return minutes == 24 * 60 ? "day" : "\(minutes / (24 * 60)) days" }
        if minutes % 60 == 0 { return minutes == 60 ? "hour" : "\(minutes / 60) hours" }
        return "\(minutes) minutes"
    }
}
