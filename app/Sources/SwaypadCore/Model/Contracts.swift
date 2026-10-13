import CoreGraphics
import Foundation
import Observation

public enum Direction: String, Codable, Sendable { case up, down, left, right }

/// What the HUD draws. One value type, replaced on every input frame.
public struct FieldState: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case ready                                   // key held, nothing moved
        case tracking(Direction)                     // axis locked, below threshold
        case adjusting                               // continuous axis is live
        case armed(Direction)                        // release fires it
        case needsConfirm(Direction)                 // click fires it
        case picked(needsClick: Bool)                // a ring slot: let go, or click
        case fired(Direction?, label: String)        // just happened
        case blocked(reason: String)                 // did not happen, and why
    }
    public var phase: Phase = .ready
    /// Where the finger landed. Fixed until it lifts, so sliding off an edge never changes control.
    public var area: Area = .centre
    /// Finger position on the pad, 0...1 from bottom left. nil when macOS reports only movement.
    public var touch: CGPoint?
    /// Finger travel, rubber-banded, each axis in -1...1. Only the locked axis is non-zero.
    public var offset: CGPoint = .zero
    /// Honest reading of a continuous target, 0...1. nil when macOS gives no value.
    public var value: Double?
    public var isMuted = false
    public var stepCount = 0
    /// What a selection currently points at, e.g. an agent session: project, then its reported status.
    /// While set, the HUD shows these instead of the action's own label.
    public var title: String?
    public var detail: String?
    /// A chosen saved prompt, while a click would send it. The whole text and the target must be
    /// drawn, and `deckWasShown` called, or the click is refused.
    public var deck: DeckState?
    /// A chosen changed file, while a click would open it.
    public var files: FileScrub?
    /// Set while the ring is up, in place of the areas of a layout.
    public var ring: RingState?
    public init() {}
}

public struct RingState: Equatable, Sendable {
    public var slots: [Control?]
    public var picked: Int?
    public init(slots: [Control?], picked: Int? = nil) { self.slots = slots; self.picked = picked }
}

/// One line in "Why didn't that work?". Never contains typed text, titles, URLs or screen contents.
public struct GestureRecord: Identifiable, Codable, Hashable, Sendable {
    public enum Outcome: String, Codable, Sendable { case fired, cancelled, blocked }
    public var id = UUID()
    public var date = Date()
    public var profileName: String
    public var appName: String
    public var label: String
    public var outcome: Outcome
    /// Plain-English sentence, with the fix when there is one.
    public var explanation: String
    public init(profileName: String, appName: String, label: String, outcome: Outcome, explanation: String) {
        self.profileName = profileName; self.appName = appName; self.label = label
        self.outcome = outcome; self.explanation = explanation
    }
}

public struct Conflict: Identifiable, Hashable, Sendable {
    public enum Severity: String, Sendable { case info, warning, blocking }
    public var id: String
    public var severity: Severity
    public var title: String
    public var detail: String
    /// Opens the right System Settings pane when there is one.
    public var settingsURL: URL?
    public init(id: String, severity: Severity, title: String, detail: String, settingsURL: URL? = nil) {
        self.id = id; self.severity = severity; self.title = title; self.detail = detail; self.settingsURL = settingsURL
    }
}

/// None of these needs a permission: macOS reports held modifiers to every app.
public enum ActivationKey: String, Codable, CaseIterable, Sendable {
    case rightOption      // The default: one key, beside the space bar.
    case globe            // Fn/Globe. macOS gives it a job of its own.
    case controlOption    // Both held together.
    case hotKey           // ⌃⌥Space held.
}

/// What the interface needs from the engine. UI code depends on this and nothing deeper.
@MainActor
public protocol SwaypadEngine: AnyObject, Observable {
    // Live state
    var isPaused: Bool { get set }
    var isHeld: Bool { get }
    var field: FieldState { get }
    var activeProfile: Profile { get }
    var frontAppName: String { get }
    var frontBundleID: String? { get }
    /// Where the pointer was when the key went down, in AppKit screen coordinates.
    var anchor: CGPoint { get }

    // Permissions
    var hasAccessibility: Bool { get }
    func requestAccessibility()

    // Settings
    var activationKey: ActivationKey { get set }
    var globalSensitivity: Double { get set }
    var leftHanded: Bool { get set }       // swaps the left and right edges
    var hapticsEnabled: Bool { get set }

    // Profiles
    var profiles: [Profile] { get }
    func save(_ profile: Profile)
    func resetToBuiltIn(_ id: String)
    func delete(_ id: String)
    func exportProfiles(_ ids: [String]) throws -> Data
    func importProfiles(_ data: Data) throws -> [Profile]   // validated, not yet saved
    var ring: Ring { get }
    func save(_ ring: Ring)
    func resetRing()
    func exportRing() throws -> Data
    /// Checks a layout file and puts it up for review. Nothing is saved.
    func openLayout(_ data: Data, file name: String) throws -> ProfileProposal
    func conflicts(for profile: Profile) -> [Conflict]
    /// The menu commands of a running app, read now and not kept. Empty without Accessibility.
    func menuCommands(for bundleID: String?) async -> [MenuCommand]
    var systemConflicts: [Conflict] { get }

    // Layout changes proposed from the command line
    var proposals: [ProfileProposal] { get }
    func accept(_ proposal: ProfileProposal)
    func reject(_ proposal: ProfileProposal)

    // Diagnostics
    var records: [GestureRecord] { get }
    func clearRecords()

    // Agents
    var sessions: [AgentSession] { get }
    var selectedSessionID: String? { get set }
    func open(_ session: AgentSession)
    func openDiff(_ session: AgentSession)
    var agentIntegrations: [AgentIntegration] { get }
    func installIntegration(_ kind: AgentKind) throws
    func removeIntegration(_ kind: AgentKind) throws
    /// Shell command per project directory for "run saved test".
    var testCommands: [String: String] { get set }

    /// The saved prompts, kept in their own private file.
    var prompts: [SavedPrompt] { get set }
    /// The interface drew this prompt and its target in full. Until then a click sends nothing.
    func deckWasShown(_ deck: DeckState)
    /// What is left of each usage limit, when `limitsEnabled`.
    var limits: [AgentLimit] { get }
    var limitsEnabled: Bool { get set }
    /// Keep the Mac from idle sleep while a session is reported working. Off by default.
    var keepAwakeWhileWorking: Bool { get set }
    /// What a `.newSession` prompt starts.
    var newSession: NewSessionSettings { get set }

    /// Folders T3 Code is asked about, besides those of sessions already seen.
    var projectFolders: [String] { get set }
    /// Why the last Open or Changes button did nothing. The interface shows it once and clears it.
    var problem: String? { get set }

    /// Holding Shift as well as the activation key switches to the coding-agent profile from any app.
    var agentLayerEnabled: Bool { get set }

    /// Restart quietly after the window was used, to give its memory back. On by default.
    var restartsWhenIdle: Bool { get set }

    func start()
    /// Stops the tap, returns the pointer, and stays off until the user turns it back on.
    func emergencyDisable()
}

public struct AgentIntegration: Identifiable, Hashable, Sendable {
    public var id: AgentKind { kind }
    public var kind: AgentKind
    public var isInstalled: Bool
    /// What it can and cannot report, in one honest sentence.
    public var capability: String
    public var limitation: String
    /// Whether the tool itself was found on this Mac. An installed hook can be removed either way.
    public var isAvailable: Bool
    public init(kind: AgentKind, isInstalled: Bool, capability: String, limitation: String, isAvailable: Bool = true) {
        self.kind = kind; self.isInstalled = isInstalled; self.capability = capability; self.limitation = limitation
        self.isAvailable = isAvailable
    }
}
