import Foundation

/// The interaction model, as data.
///
/// Hold the activation key and the trackpad becomes a *field* with five areas. Where the finger
/// lands picks the area. Each edge is a fader you slide along; the centre has four directions.
/// There is nothing else, so a profile can never become a grid.
public struct Profile: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var mode: Mode
    /// Bundle identifiers this profile applies to. Empty means "any app without its own profile".
    public var bundleIDs: [String]
    public var centre: Field
    public var edges: Edges
    /// Click while holding. Shown in the centre of the field.
    public var click: Control?
    /// 0.25...4, multiplied into finger travel.
    public var sensitivity: Double
    public var isBuiltIn: Bool

    public init(id: String, name: String, mode: Mode, bundleIDs: [String], centre: Field, edges: Edges = Edges(),
                click: Control? = nil, sensitivity: Double = 1, isBuiltIn: Bool = false) {
        self.id = id; self.name = name; self.mode = mode; self.bundleIDs = bundleIDs
        self.centre = centre; self.edges = edges; self.click = click
        self.sensitivity = sensitivity; self.isBuiltIn = isBuiltIn
    }
}

public extension Field {
    /// Both axes step, so the two can share one slide.
    var canBeFree: Bool {
        func steps(_ axis: FieldAxis?) -> Bool {
            guard case .pair(let negative, let positive)? = axis else { return false }
            let present = [negative, positive].compactMap { $0 }
            return !present.isEmpty && present.allSatisfy { $0.commit == .step }
        }
        return steps(vertical) && steps(horizontal)
    }
}

/// Eight slots around a circle, the same in every app. Slot 0 is at the top, the rest follow
/// clockwise, and an empty one is nil.
public struct Ring: Codable, Hashable, Sendable {
    public static let count = 8
    /// The ring's place in lists that otherwise hold layouts. No layout may take it.
    public static let listID = "swaypad.ring"
    public private(set) var slots: [Control?]

    public init(_ slots: [Control?] = []) {
        self.slots = Array((slots + Array(repeating: nil, count: Ring.count)).prefix(Ring.count))
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try values.decode([Control?].self, forKey: .slots))
    }

    public subscript(_ i: Int) -> Control? {
        get { slots.indices.contains(i) ? slots[i] : nil }
        set { if slots.indices.contains(i) { slots[i] = newValue } }
    }

    /// Where a slot sits, for labels.
    public static let places = ["Top", "Top right", "Right", "Bottom right", "Bottom", "Bottom left", "Left", "Top left"]
}

public enum Mode: String, Codable, CaseIterable, Sendable {
    case system, browser, code, creative, meeting, agents, custom
}

/// Up/down is an axis (one continuous thing) or two separate directions; same for left/right.
public struct Field: Codable, Hashable, Sendable {
    public var vertical: FieldAxis?
    public var horizontal: FieldAxis?
    /// When both axes step, one slide can use both without lifting. Absent means the slide keeps to one.
    public var free: Bool?
    public init(vertical: FieldAxis? = nil, horizontal: FieldAxis? = nil, free: Bool? = nil) {
        self.vertical = vertical; self.horizontal = horizontal; self.free = free
    }
    public var isEmpty: Bool { vertical == nil && horizontal == nil }
}

/// One control per edge, worked by sliding along it. Up is positive on the left and right edges,
/// right is positive on the top and bottom edges.
public struct Edges: Codable, Hashable, Sendable {
    public var left, right, top, bottom: FieldAxis?
    public init(left: FieldAxis? = nil, right: FieldAxis? = nil, top: FieldAxis? = nil, bottom: FieldAxis? = nil) {
        self.left = left; self.right = right; self.top = top; self.bottom = bottom
    }
    public subscript(_ area: Area) -> FieldAxis? {
        get { switch area { case .left: left; case .right: right; case .top: top; case .bottom: bottom; case .centre: nil } }
        set { switch area { case .left: left = newValue; case .right: right = newValue; case .top: top = newValue; case .bottom: bottom = newValue; case .centre: break } }
    }
}

public enum Area: String, Codable, CaseIterable, Sendable {
    case centre, left, right, top, bottom
    public var isVertical: Bool { self == .left || self == .right }
}

public enum FieldAxis: Codable, Hashable, Sendable {
    /// Follows the finger 1:1 (volume). Up/right increases.
    case continuous(ContinuousTarget)
    /// Two opposed actions. `negative` is left or down, `positive` is right or up.
    case pair(negative: Control?, positive: Control?)
}

public enum ContinuousTarget: String, Codable, CaseIterable, Sendable {
    case volume       // readable and writable: shows a real percentage
    case brightness   // stepped through the brightness keys; no public readout
}

public struct Control: Codable, Hashable, Sendable {
    public var label: String
    /// SF Symbol name used in the HUD and the editor.
    public var symbol: String
    public var action: Action
    public var commit: Commit
    public init(_ label: String, symbol: String, _ action: Action, commit: Commit = .release) {
        self.label = label; self.symbol = symbol; self.action = action; self.commit = commit
    }
}

/// When a directional action really happens. This is the safety model.
public enum Commit: String, Codable, CaseIterable, Sendable {
    /// Fires once per detent of travel, reversible by moving back (switch tab, zoom).
    case step
    /// Arms while the finger is out, fires when the activation key is released. Move back to cancel.
    case release
    /// Arms, then needs a click while still holding. For disruptive actions.
    case confirm
}

public struct KeyStroke: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    public var command, shift, option, control: Bool
    /// Human-readable, e.g. "⇧⌘T".
    public var display: String
    public init(_ display: String, keyCode: UInt16, command: Bool = false, shift: Bool = false, option: Bool = false, control: Bool = false) {
        self.display = display; self.keyCode = keyCode
        self.command = command; self.shift = shift; self.option = option; self.control = control
    }
}

public enum Action: Codable, Hashable, Sendable {
    case keystroke(KeyStroke)
    case media(MediaKey)
    case window(WindowPlacement)
    case screenshot
    /// Mutes or unmutes the default microphone.
    case microphone
    /// Runs a named shortcut from the Shortcuts app. This is how Focus is switched.
    case shortcut(name: String)
    /// Passes the selection (copied with the user's own Copy command) to a named shortcut.
    case sendSelection(shortcut: String)
    /// A command the user saved themselves, run in a directory they chose.
    case shell(name: String, command: String, directory: String?)
    case openURL(String)
    /// A command in the front app's menu bar, by the titles leading to it.
    case menu(path: [String])
    /// Opens an app, or brings it forward if it is already open.
    case openApp(bundleID: String, name: String)
    /// Types a snippet where the insertion point is. The clipboard is not touched.
    case text(String)
    case agent(AgentAction)
    case sequence([Action])
}

public enum MediaKey: String, Codable, CaseIterable, Sendable { case playPause, next, previous }
public enum WindowPlacement: String, Codable, CaseIterable, Sendable { case left, right, maximize, center }

public enum AgentAction: String, Codable, CaseIterable, Sendable {
    case nextNeedingAttention, previousSession, nextSession, openSession, openDiff, runSavedTest, reviewPermission
    /// Choose a saved prompt. Only a click while still holding sends it.
    case previousPrompt, nextPrompt
    /// Walk the selected session's uncommitted files. A click while holding opens one.
    case previousFile, nextFile
    /// Start a session in the selected session's folder. Always needs a click.
    case startSession
    /// Change how hard a new session is asked to think.
    case lowerEffort, raiseEffort
}

/// The export format. `version` lets a later app refuse or migrate honestly.
public struct ProfileDocument: Codable, Sendable {
    public static let currentVersion = 1
    public var format = "swaypad.profiles"
    public var version = ProfileDocument.currentVersion
    public var profiles: [Profile]
    /// Absent while the ring is the one Swaypad ships.
    public var ring: Ring?
    public init(profiles: [Profile], ring: Ring? = nil) { self.profiles = profiles; self.ring = ring }
}
