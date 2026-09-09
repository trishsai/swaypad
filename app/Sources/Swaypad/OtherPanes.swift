import SwaypadCore
import SwiftUI

// MARK: Agents

struct AgentsPane: View {
    let engine: any SwaypadEngine
    @Bindable var nav: Navigation

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PaneHeader(title: "Coding agents", detail: "Every status here was reported by the agent’s own integration. If a tool doesn’t report something, Swaypad says so instead of guessing.") { EmptyView() }
                if engine.sessions.isEmpty { empty } else { sessions }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Integrations").font(.system(size: 15, weight: .semibold))
                    ForEach(engine.agentIntegrations) { integration($0) }
                }
                if engine.agentIntegrations.contains(where: { $0.kind == .t3 && $0.isInstalled }) { folders }
                if !directories.isEmpty { tests }
            }
            .padding(28).frame(maxWidth: 820, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .alert("That didn’t work", isPresented: .init(get: { engine.problem != nil }, set: { if !$0 { engine.problem = nil } })) {} message: { Text(engine.problem ?? "") }
        .sheet(item: $nav.reviewing) { PermissionReview(session: $0, open: { engine.open($0) }) }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No sessions reported yet").font(.system(size: 15, weight: .semibold))
            Text("Turn on an integration below, then start or continue a session. It appears here the first time the agent reports in.").foregroundStyle(Stone.secondary)
        }
        .font(.system(size: 13)).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.panel).fill(Stone.raised))
    }

    private var sessions: some View {
        VStack(spacing: 1) {
            ForEach(engine.sessions) { s in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: s.status.symbol).font(.system(size: 14, weight: .semibold)).frame(width: 20)
                        .foregroundStyle(s.status.needsAttention ? Ink.deep : Stone.secondary)
                        .padding(5).background { if s.status.needsAttention { Circle().fill(lamp) } }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) { Text(s.project).font(.system(size: 13, weight: .semibold)); Text(s.status.title).font(.system(size: 12)).foregroundStyle(Stone.secondary) }
                        Text(s.summary).font(.system(size: 13)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        Text("\(s.source), \(s.updatedAt.formatted(.relative(presentation: .named)))").font(.system(size: 11)).foregroundStyle(Stone.secondary)
                    }
                    Spacer(minLength: 12)
                    if s.permissionDetail != nil { Button("Read request") { nav.reviewing = s } }
                    Button("Changes") { engine.openDiff(s) }.help("Open this project’s uncommitted changes")
                    Button("Open") { engine.open(s) }.help("Open this exact session")
                }
                .controlSize(.small).padding(12)
                .background(s.id == engine.selectedSessionID ? Stone.sunken : Stone.raised)
                .contentShape(Rectangle()).onTapGesture { engine.selectedSessionID = s.id }
                .accessibilityElement(children: .contain)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }

    private func integration(_ i: AgentIntegration) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(i.kind.title).font(.system(size: 13, weight: .semibold))
                Text(i.capability).font(.system(size: 12))
                Text(i.limitation).font(.system(size: 12)).foregroundStyle(Stone.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(i.isInstalled ? "Turn off" : "Turn on") {
                do { i.isInstalled ? try engine.removeIntegration(i.kind) : try engine.installIntegration(i.kind) } catch { engine.problem = error.localizedDescription }
            }
        }
        .padding(14).background(RoundedRectangle(cornerRadius: Radius.panel).fill(Stone.raised))
    }

    private var folders: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("T3 Code projects").font(.system(size: 15, weight: .semibold))
            Text("T3 Code answers one project at a time, so add the folders you want to follow.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            ForEach(engine.projectFolders, id: \.self) { d in
                HStack {
                    Text((d as NSString).lastPathComponent).lineLimit(1).help(d)
                    Spacer()
                    Button("Remove") { engine.projectFolders.removeAll { $0 == d } }.accessibilityLabel("Remove \((d as NSString).lastPathComponent)")
                }
                .frame(maxWidth: 480).controlSize(.small)
            }
            Button("Add a folder…") {
                let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true; p.prompt = "Add"
                if p.runModal() == .OK { engine.projectFolders += p.urls.map(\.path).filter { !engine.projectFolders.contains($0) } }
            }
        }
        .font(.system(size: 13))
    }

    private var directories: [String] { Array(Set(engine.sessions.map(\.directory)).union(engine.testCommands.keys)).sorted() }
    private var tests: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Saved test commands").font(.system(size: 15, weight: .semibold))
            Text("Run in the project’s own folder, only after you confirm with a click.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            ForEach(directories, id: \.self) { d in
                HStack {
                    Text((d as NSString).lastPathComponent).frame(width: 150, alignment: .leading).lineLimit(1).help(d)
                    TextField("", text: .init(get: { engine.testCommands[d] ?? "" }, set: { engine.testCommands[d] = $0.isEmpty ? nil : $0 }), prompt: Text("npm test"))
                        .font(.system(size: 13, design: .monospaced)).textFieldStyle(.roundedBorder).frame(maxWidth: 320).accessibilityLabel("Test command for \((d as NSString).lastPathComponent)")
                }
            }
        }
        .font(.system(size: 13))
    }
}

private struct PermissionReview: View {
    let session: AgentSession
    let open: (AgentSession) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(session.project) is asking for permission").font(.system(size: 17, weight: .semibold))
            ScrollView { Text(session.permissionDetail ?? "").font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12) }
                .frame(minHeight: 120, maxHeight: 320).background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
            Text("Swaypad never answers for you. Approve or deny it in the session itself.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            HStack { Spacer(); Button("Close") { dismiss() }.keyboardShortcut(.cancelAction); Button("Open session") { open(session); dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20).frame(width: 520)
    }
}

extension AgentKind { var title: String { switch self { case .claudeCode: "Claude Code"; case .codex: "Codex"; case .t3: "T3 Code" } } }
extension AgentStatus {
    var title: String { switch self { case .working: "Working"; case .needsPermission: "Needs permission"; case .needsInput: "Waiting for you"; case .finished: "Finished"; case .failed: "Failed"; case .unknown: "Status not reported" } }
    var symbol: String { switch self { case .working: "circle.dotted"; case .needsPermission: "hand.raised.fill"; case .needsInput: "bubble.left.fill"; case .finished: "checkmark"; case .failed: "xmark"; case .unknown: "questionmark" } }
}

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
                    ForEach(ActivationKey.allCases, id: \.self) { Text($0.needsAccessibility ? $0.name : "\($0.name), works without permission").tag($0) }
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
                Text("Needed for the Globe, Option and Control keys, and for pressing shortcuts in other apps. Volume, saved commands and agent sessions work without it.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            } header: { Text("Permission") }
            Section {
                LabeledContent("Sensitivity") {
                    Slider(value: .init(get: { engine.globalSensitivity }, set: { engine.globalSensitivity = $0 }), in: 0.5...2) { Text("Sensitivity") } minimumValueLabel: { Text("Calm") } maximumValueLabel: { Text("Quick") }.labelsHidden().frame(width: 280)
                }
                Toggle("Swap the left and right edges", isOn: .init(get: { engine.leftHanded }, set: { engine.leftHanded = $0 }))
                Toggle("Tap back on each step", isOn: .init(get: { engine.hapticsEnabled }, set: { engine.hapticsEnabled = $0 }))
            } header: { Text("Feel") }
            Section {
                LabeledContent("Turn off from anywhere") { KeyCap(text: "⌃ ⌥ ⌘ esc") }
                LabeledContent("Tutorial") { Button("Show again") { nav.isTutorialOpen = true } }
            } header: { Text("Safety and help") }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden).frame(maxWidth: 680).frame(maxWidth: .infinity, alignment: .leading)
    }
}
