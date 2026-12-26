import SwaypadCore
import SwiftUI

/// One gesture, then one app. Each step is done with the real engine; nothing advances on a timer.
struct Tutorial: View {
    let engine: any SwaypadEngine
    let done: () -> Void

    enum Step: Int, CaseIterable { case hold, volume, feel, app, stop }
    @State private var step: Step
    @State private var didHold = false
    @State private var didAdjust = false

    init(engine: any SwaypadEngine, step: Step = .hold, done: @escaping () -> Void) {
        self.engine = engine; self.done = done; _step = State(initialValue: step)
    }

    var body: some View {
        VStack(spacing: 0) {
            stage.frame(height: 292).frame(maxWidth: .infinity).background(Stone.sunken)
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.system(size: 22, weight: .semibold)).tracking(-0.3).accessibilityAddTraits(.isHeader)
                Text(detail).font(.system(size: 14)).foregroundStyle(Stone.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                extra
                Spacer(minLength: 0)
                HStack {
                    HStack(spacing: 6) {
                        ForEach(Step.allCases, id: \.self) { s in Capsule().fill(s == step ? Stone.text : Stone.line).frame(width: s == step ? 18 : 6, height: 6) }
                    }
                    .animation(Motion.settle, value: step)
                    .accessibilityElement().accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
                    Spacer()
                    if step != .stop { Button("Skip tutorial", action: done).buttonStyle(.borderless) }
                    Button(step == .stop ? "Start using Swaypad" : "Continue") { step == .stop ? done() : advance() }
                        .keyboardShortcut(.defaultAction).controlSize(.large)
                }
            }
            .padding(24)
        }
        .frame(width: 580, height: 580).background(Stone.window).foregroundStyle(Stone.text)
        .onChange(of: engine.isHeld) { _, held in if held { didHold = true } }
        .onChange(of: engine.field.phase) { _, p in if p == .adjusting { didAdjust = true } }
    }

    private func advance() { if let next = Step(rawValue: step.rawValue + 1) { step = next } }

    // MARK: Stage: the live field, and a plain drawing of the trackpad under it

    private var stage: some View {
        VStack(spacing: 18) {
            FieldView(profile: step == .app ? shown(appProfile) : engine.isHeld ? engine.activeProfile : shown(engine.profiles.first { $0.bundleIDs.isEmpty } ?? engine.activeProfile),
                      state: engine.isHeld ? engine.field : FieldState(), isHeld: engine.isHeld,
                      appName: step == .app ? appProfile.name : "Everywhere")
                .opacity(engine.isHeld || step == .app ? 1 : 0.32)
                .animation(Motion.quick, value: engine.isHeld)
            KeyCap(text: engine.activationKey.glyph).scaleEffect(engine.isHeld ? 0.95 : 1).animation(Motion.quick, value: engine.isHeld)
        }
    }

    private var volumeEdge: String { engine.leftHanded ? "left" : "right" }
    private func shown(_ p: Profile) -> Profile { engine.leftHanded ? p.mirrored : p }

    private var appProfile: Profile {
        engine.profiles.first { p in p.mode == .browser && p.bundleIDs.contains { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil } } ?? engine.activeProfile
    }

    private var title: String {
        switch step {
        case .hold: didHold ? "That’s the guide" : "Hold \(engine.activationKey.name)"
        case .volume: didAdjust ? "That’s your real volume" : "Now slide up or down along the \(volumeEdge) edge"
        case .feel: "Set how far your finger travels"
        case .app: "In \(appProfile.name), the edges do different things"
        case .stop: "Turn it off any time"
        }
    }
    private var detail: String {
        switch step {
        case .hold: didHold ? "It shows what your trackpad does right now. Let go and the trackpad is completely normal again." : "Keep it down. A guide appears on your display and the pointer stays put."
        case .volume: didAdjust ? "The number is read back from your Mac’s output, so it is always true." : "Keep holding \(engine.activationKey.name), touch the \(volumeEdge) edge of the trackpad and slide. The other edges and the middle each do something else."
        case .feel: "Try the volume again after each change. You can fine-tune every app separately later."
        case .app: "Swaypad switches when you change app. Edges count steps as you slide, and sliding back reverses them. The middle waits until you release the key, so you can move back to cancel."
        case .stop: "Press Control, Option, Command and Escape together. Swaypad lets go of the trackpad at once and stays off until you turn it back on."
        }
    }

    @ViewBuilder private var extra: some View {
        switch step {
        case .feel:
            HStack(spacing: 20) {
                Slider(value: .init(get: { engine.globalSensitivity }, set: { engine.globalSensitivity = $0 }), in: 0.5...2) { Text("Sensitivity") } minimumValueLabel: { Text("Calm") } maximumValueLabel: { Text("Quick") }.labelsHidden().frame(width: 280)
                Toggle("Swap the left and right edges", isOn: .init(get: { engine.leftHanded }, set: { engine.leftHanded = $0 }))
            }
            .font(.system(size: 13))
        case .app where !engine.hasAccessibility:
            HStack(spacing: 12) {
                Text("Pressing shortcuts in other apps needs Accessibility. Swaypad doesn’t read what you type.").font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                Button("Allow…") { engine.requestAccessibility() }
            }
        case .stop: KeyCap(text: "⌃ ⌥ ⌘ esc")
        default: EmptyView()
        }
    }
}
