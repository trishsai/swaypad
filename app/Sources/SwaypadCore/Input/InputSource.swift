import CoreGraphics
import Foundation

public enum CancelReason: String, Equatable, Sendable {
    case otherKey, appChanged, captureLost, noFocus, timeout, sleep, sessionSwitch, paused, emergency

    public var explanation: String {
        switch self {
        case .otherKey: "Another key was pressed while you were holding, so nothing ran."
        case .appChanged: "The front app changed while you were holding, so nothing ran."
        case .captureLost: "macOS took the trackpad back mid-gesture, so nothing ran. Try again."
        case .noFocus: "macOS wouldn’t let Swaypad read the trackpad just then. Let go of the key and hold it again."
        case .timeout: "The key was held for more than 20 seconds, so Swaypad let go. Release it and press again."
        case .sleep: "Your Mac went to sleep, so the gesture was dropped."
        case .sessionSwitch: "You switched user, so the gesture was dropped."
        case .paused: "Swaypad was paused, so nothing ran."
        case .emergency: "Emergency stop. Swaypad stays off until you turn it back on."
        }
    }
}

/// Positions and movement are fractions of the pad: x to the right, y up, origin at the bottom left.
public enum InputEvent: Equatable, Sendable {
    case began(shift: Bool)
    case ended
    /// A finger came down. nil when the capture layer cannot tell where.
    case landed(CGPoint?)
    /// Travel since the previous event, plus the finger position when known.
    case moved(delta: CGPoint, touch: CGPoint?)
    case lifted
    case click
    case shift(Bool)
    /// Command went down or came up during a hold. It switches to the ring and back.
    case command(Bool)
    case cancelled(CancelReason)
}

/// The capture layer. Whatever proves to work on real hardware implements this.
///
/// Events arrive on the main actor. A source must ignore events whose `eventSourceUserData`
/// is `KeystrokeSender.marker`: those are Swaypad's own, not the user typing.
@MainActor
public protocol InputSource: AnyObject {
    var onEvent: ((InputEvent) -> Void)? { get set }
    /// Listens for this activation key. Throws a plain explanation when it cannot.
    func start(_ key: ActivationKey) throws
    /// Releases the pointer and stops listening. Safe to call twice.
    func stop()
    /// The engine dropped the current hold (app changed, time limit, sleep). Give the trackpad back
    /// now and send nothing more until the key is pressed again.
    func cancelHold(_ reason: CancelReason)
    /// Non-nil while the source has made Swaypad the active app to read the trackpad: the app it
    /// took the keyboard from. That app is still the target, and Swaypad coming to the front is not
    /// a change of app. Set before `.began` is sent and cleared once focus is back.
    var focusOwner: FrontApp? { get }
    /// Waits for that app to have the keyboard again. false means it could not be given back, so
    /// nothing may be typed. True at once when focus was never taken.
    func focusReturned() async -> Bool
}

extension InputSource {
    public var focusOwner: FrontApp? { nil }
    public func focusReturned() async -> Bool { true }
}

/// Test double: events are whatever the test sends.
@MainActor
public final class ScriptedInputSource: InputSource {
    public var onEvent: ((InputEvent) -> Void)?
    public private(set) var activationKey: ActivationKey?
    public private(set) var cancelledHolds = 0
    public private(set) var focusOwner: FrontApp?
    private let gate = FocusGate()
    public init() {}
    /// Acts like a source that has to take the keyboard from `app`.
    public func borrowFocus(from app: FrontApp) { focusOwner = app; gate.close() }
    public func returnFocus(_ returned: Bool = true) { focusOwner = nil; gate.open(returned) }
    public func focusReturned() async -> Bool { await gate.passage() }
    public func cancelHold(_ reason: CancelReason) { cancelledHolds += 1 }
    public func start(_ key: ActivationKey) throws { activationKey = key }
    public func stop() { activationKey = nil }
    public func send(_ events: InputEvent...) { events.forEach { onEvent?($0) } }
}
