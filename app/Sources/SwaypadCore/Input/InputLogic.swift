import CoreGraphics
import Foundation

// The parts of trackpad capture that need no finger and no window, so they can be tested.

/// A key that can be part of an activation chord, as far as the Mac reports it.
enum KeyPart: Sendable { case control, option, rightOption, function, shift, command, rightCommand, space }

extension ActivationKey {
    var chord: Set<KeyPart> {
        switch self {
        case .hotKey: [.control, .option, .space]
        case .globe: [.function]
        case .rightOption: [.rightOption]
        case .controlOption: [.control, .option]
        }
    }

    /// Whether what is held could be a press of this key and not part of some other shortcut.
    func canStart(_ down: Set<KeyPart>) -> Bool {
        // Right Command sits beside right Option, so one thumb can press both and open the ring at
        // once. Any other Command means some other shortcut.
        guard down.isSuperset(of: chord), !down.contains(.command) || (self == .rightOption && down.contains(.rightCommand)) else { return false }
        switch self {
        case .hotKey: return true
        case .globe: return down.isDisjoint(with: [.control, .option])
        case .rightOption: return !down.contains(.control)
        case .controlOption: return !down.contains(.function)
        }
    }
}

extension ActivationKey {
    /// Whether a press already under way is still this key once Command has joined it. With ⌃⌥,
    /// Command this early is some other shortcut; added after the guide is up, it opens the ring.
    func stillPending(_ down: Set<KeyPart>) -> Bool {
        switch self {
        case .rightOption, .globe: canStart(down.subtracting([.command, .rightCommand]))
        case .controlOption, .hotKey: canStart(down)
        }
    }
}

/// Release found by polling. It only trusts what polling has shown: a part that was never seen
/// down says nothing by being up, because macOS may simply not report it.
struct ChordWatch {
    let chord: Set<KeyPart>
    private var seen = Set<KeyPart>()
    private var misses = 0
    init(_ chord: Set<KeyPart>) { self.chord = chord }

    /// True once any part of the chord has been up for two readings running.
    mutating func released(_ down: Set<KeyPart>) -> Bool {
        seen.formUnion(down.intersection(chord))
        misses = seen.isSubset(of: down) ? 0 : misses + 1
        return misses >= 2
    }
}

/// One finger on the pad, 0...1 from the bottom left.
struct TouchSample: Equatable, Sendable {
    var id: Int
    var position: CGPoint
    var isDown: Bool
}

/// Follows one finger. A second finger is ignored until it lifts, so it can neither move the
/// area nor jump the value.
struct FingerTracker {
    private var finger: (id: Int, at: CGPoint)?
    private var ignored = Set<Int>()

    mutating func apply(_ samples: [TouchSample]) -> [InputEvent] {
        let down = samples.filter(\.isDown)
        var events = [InputEvent]()
        if let held = finger {
            if let now = down.first(where: { $0.id == held.id }) {
                let delta = CGPoint(x: now.position.x - held.at.x, y: now.position.y - held.at.y)
                finger = (held.id, now.position)
                if delta != .zero { events.append(.moved(delta: delta, touch: now.position)) }
            } else {
                finger = nil
                events.append(.lifted)
            }
        }
        ignored.formIntersection(down.map(\.id))
        if finger == nil, let next = down.filter({ !ignored.contains($0.id) }).min(by: { $0.id < $1.id }) {
            finger = (next.id, next.position)
            events.append(.landed(next.position))
        }
        ignored.formUnion(down.map(\.id).filter { $0 != finger?.id })
        return events
    }
}

/// Decides, tick by tick, whether the app the keyboard was borrowed from has it again.
struct FocusReturn {
    enum Step: Equatable { case wait, done, retry, movedOn, gaveUp }
    static let limit = 1.5, retryEvery = 0.3

    let target: pid_t
    let me: pid_t
    let started: TimeInterval
    /// How long to keep watching before "done" counts, for an activation that may still be on its way.
    let quiet: TimeInterval
    private var attempts = 1
    private var settled = 0

    init(target: pid_t, me: pid_t, started: TimeInterval, quiet: TimeInterval = 0) {
        self.target = target; self.me = me; self.started = started; self.quiet = quiet
    }

    mutating func step(front: pid_t?, selfActive: Bool, now: TimeInterval) -> Step {
        if front == target && !selfActive {
            // Seen twice, so a key window has had a moment to come with it.
            settled += 1
            return settled >= 2 && now - started >= quiet ? .done : .wait
        }
        settled = 0
        if let front, front != target, front != me { return .movedOn }
        let waited = now - started
        if waited >= Self.limit { return .gaveUp }
        if waited >= Self.retryEvery * Double(attempts) { attempts += 1; return .retry }
        return .wait
    }
}

/// Holds back anything that types until the keyboard is back where it belongs.
@MainActor
final class FocusGate {
    private var waiting: [CheckedContinuation<Bool, Never>] = []
    private var isClosed = false
    private var last = true

    func close() { isClosed = true }

    func open(_ returned: Bool) {
        isClosed = false
        last = returned
        let all = waiting
        waiting = []
        all.forEach { $0.resume(returning: returned) }
    }

    /// The answer of the last opening when the gate is already open.
    func passage() async -> Bool {
        guard isClosed else { return last }
        return await withCheckedContinuation { waiting.append($0) }
    }
}

extension Action {
    /// Whether running this needs, or would disturb, the keyboard being back with the target app.
    /// Picking a session only changes the guide, and media keys and saved commands go nowhere near it.
    var waitsForFocus: Bool {
        switch self {
        case .media, .microphone, .shell, .agent(.previousSession), .agent(.nextSession), .agent(.nextNeedingAttention), .agent(.runSavedTest),
             .agent(.previousPrompt), .agent(.nextPrompt), .agent(.previousFile), .agent(.nextFile),
             .agent(.lowerEffort), .agent(.raiseEffort): false
        case .sequence(let steps): steps.contains { $0.waitsForFocus }
        default: true
        }
    }
}
