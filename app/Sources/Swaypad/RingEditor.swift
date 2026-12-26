import SwaypadCore
import SwiftUI

/// The ring, edited where it is drawn: click a slot, choose what it does with the same editor the
/// areas of a layout use.
struct RingEditor: View {
    let engine: any SwaypadEngine
    let share: () -> Void
    @State private var slot = 0

    private var binding: Control? { engine.ring[slot] }

    private func set(_ control: Control?) {
        var ring = engine.ring
        ring[slot] = control
        engine.save(ring)
    }

    /// Lists are chosen from on the coding agents layout, so those actions have nothing to do here.
    private let agentActions: [AgentAction] = AgentAction.allCases.filter {
        ![.previousPrompt, .nextPrompt, .previousFile, .nextFile, .lowerEffort, .raiseEffort].contains($0)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PaneHeader(title: "Ring", detail: "Hold \(engine.activationKey.name) and Command, then slide toward one. It is the same in every app.") {
                    HStack {
                        Button("Share this ring…", action: share).help("Save the ring to a file you can give someone")
                        Button("Reset") { engine.resetRing() }.help("Put the ring back to the way it shipped")
                    }
                }
                HStack(alignment: .top, spacing: 28) {
                    RingView(state: preview, selection: slot) { slot = $0 }.padding(.bottom, 6)
                    inspector.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(28)
        }
    }

    private var preview: FieldState {
        var state = FieldState()
        state.ring = RingState(slots: engine.ring.slots)
        return state
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Ring.places[slot]).foregroundStyle(Stone.secondary)
                Text(binding?.label ?? "Nothing happens").font(.system(size: 17, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Action").font(.system(size: 12, weight: .semibold))
                ActionMenu(current: binding?.label ?? "Nothing", allowsContinuous: false, pickContinuous: { _ in }, pick: set, agentActions: agentActions)
            }
            if let binding {
                ActionDetail(binding: binding) { set($0) }.id(slot)
                VStack(alignment: .leading, spacing: 6) {
                    Text("When it runs").font(.system(size: 12, weight: .semibold))
                    if alwaysClicks(binding) {
                        Text("After a click to confirm, always, because of what it does.").foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Picker("When it runs", selection: .init(get: { binding.commit == .confirm ? Commit.confirm : .release }, set: { var b = binding; b.commit = $0; set(b) })) {
                            Text("When you let go").tag(Commit.release)
                            Text("After a click to confirm").tag(Commit.confirm)
                        }
                        .labelsHidden().pickerStyle(.radioGroup)
                    }
                }
                Button("Remove from the ring") { set(nil) }
            }
        }
        .font(.system(size: 13))
    }

    private func alwaysClicks(_ control: Control) -> Bool {
        var released = control
        released.commit = .release
        return released.ringNeedsClick
    }
}
