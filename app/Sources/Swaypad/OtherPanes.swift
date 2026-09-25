import SwaypadCore
import SwiftUI

// MARK: Why

struct WhyPane: View {
    let engine: any SwaypadEngine
    let nav: Navigation
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PaneHeader(title: "Why didn’t it work?", detail: "The last 50 gestures and what happened to each. Kept in memory only. No typed text, window titles or web addresses are recorded.") {
                    Button("Clear") { engine.clearRecords() }.disabled(engine.records.isEmpty)
                }
                ForEach(engine.systemConflicts) { ConflictRow(conflict: $0) }
                if engine.records.isEmpty {
                    Text("Nothing yet. Hold \(engine.activationKey.name) and move a finger, then look here.").font(.system(size: 13)).foregroundStyle(Stone.secondary)
                } else {
                    VStack(spacing: 1) {
                        ForEach(engine.records) { r in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: r.outcome == .fired ? "checkmark" : r.outcome == .cancelled ? "arrow.uturn.backward" : "exclamationmark.triangle.fill").font(.system(size: 13, weight: .semibold)).frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(r.label) in \(r.appName)").font(.system(size: 13, weight: .semibold))
                                    Text(r.explanation).font(.system(size: 12)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 12)
                                Text(r.date.formatted(date: .omitted, time: .standard)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Stone.secondary)
                            }
                            .padding(12).background(Stone.raised).accessibilityElement(children: .combine)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
                }
            }
            .padding(28).frame(maxWidth: 820, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Settings

struct SettingsPane: View {
    let engine: any SwaypadEngine
    let nav: Navigation
    var body: some View {
        Form {
            Section {
                Picker("Hold this key", selection: .init(get: { engine.activationKey }, set: { engine.activationKey = $0 })) {
                    ForEach(ActivationKey.allCases, id: \.self) { Text($0 == .rightOption ? "Right Option" : $0.name).tag($0) }
                }
                if engine.activationKey == .globe {
                    Text("macOS also gives the Globe key its own job. In Keyboard settings, set “Press 🌐︎ key to” to Do Nothing so the emoji picker doesn’t open when you let go.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
                }
                Toggle("Hold Shift too for coding agents, in any app", isOn: .init(get: { engine.agentLayerEnabled }, set: { engine.agentLayerEnabled = $0 }))
            } header: { Text("Activation") }
            Section {
                LabeledContent("Accessibility") {
                    if engine.hasAccessibility { Label("Allowed", systemImage: "checkmark") } else { Button("Allow…") { engine.requestAccessibility() } }
                }
                Text("Needed for pressing shortcuts and menu commands in other apps, and for using selected text in a prompt. Volume, saved commands and agent sessions work without it.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            } header: { Text("Permission") }
            Section {
                LabeledContent("Sensitivity") {
                    Slider(value: .init(get: { engine.globalSensitivity }, set: { engine.globalSensitivity = $0 }), in: 0.5...2) { Text("Sensitivity") } minimumValueLabel: { Text("Calm") } maximumValueLabel: { Text("Quick") }.labelsHidden().frame(width: 280)
                }
                Toggle("Swap the left and right edges", isOn: .init(get: { engine.leftHanded }, set: { engine.leftHanded = $0 }))
                Toggle("Tap back on each step", isOn: .init(get: { engine.hapticsEnabled }, set: { engine.hapticsEnabled = $0 }))
            } header: { Text("Feel") }
            Section {
                Toggle("Keep the Mac awake while an agent is working", isOn: .init(get: { engine.keepAwakeWhileWorking }, set: { engine.keepAwakeWhileWorking = $0 }))
                Toggle("Give memory back after this window closes", isOn: .init(get: { engine.restartsWhenIdle }, set: { engine.restartsWhenIdle = $0 }))
                Text("A minute after you close this window, Swaypad quietly restarts itself. The menu bar icon may blink once.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            } header: { Text("Power and memory") }
            Section {
                LabeledContent("Turn off from anywhere") { KeyCap(text: "⌃ ⌥ ⌘ esc") }
                LabeledContent("Tutorial") { Button("Show again") { nav.isTutorialOpen = true } }
            } header: { Text("Safety and help") }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden).frame(maxWidth: 680).frame(maxWidth: .infinity, alignment: .leading)
    }
}
