import Foundation

/// Success, or a plain-English reason that says how to fix it.
public enum ActionResult: Equatable, Sendable {
    case ok(String)
    case failed(String)
    public var message: String { switch self { case .ok(let m), .failed(let m): m } }
    public var succeeded: Bool { if case .ok = self { true } else { false } }
}

/// The app that was in front when the key went down.
public struct FrontApp: Equatable, Sendable {
    public var name: String
    public var bundleID: String?
    public var pid: pid_t
    public init(name: String, bundleID: String?, pid: pid_t) { self.name = name; self.bundleID = bundleID; self.pid = pid }
}

/// Does things to the Mac. Agent actions and sequences are the engine's business, not this.
@MainActor
public protocol ActionPerforming: AnyObject {
    /// Why this would not work right now, or nil. Has no side effects.
    func check(_ control: Control, in app: FrontApp) async -> String?
    func perform(_ control: Control, in app: FrontApp) async -> ActionResult
    func stepBrightness(_ direction: Int) -> ActionResult
    /// Ends a snippet part way through, for Pause and the emergency stop.
    func stopTyping()
}

public extension ActionPerforming {
    func stopTyping() {}
}
