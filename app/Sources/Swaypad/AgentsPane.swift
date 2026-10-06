import SwaypadCore
import SwiftUI

enum AgentsTab: String, CaseIterable { case sessions = "Sessions", prompts = "Prompts", tools = "Tools" }

struct AgentsPane: View {
    let engine: any SwaypadEngine
    @Bindable var nav: Navigation

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PaneHeader(title: "Coding agents", detail: "Hold \(engine.activationKey.name) and Shift in any app. Slide the top edge for sessions, the left for prompts, the bottom for changed files.") { EmptyView() }
                Picker("Show", selection: $nav.agentsTab) { ForEach(AgentsTab.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 280)
                switch nav.agentsTab {
                case .sessions:
                    if engine.sessions.isEmpty { empty } else { sessions }
                    if engine.limitsEnabled, !engine.limits.isEmpty { UsageList(limits: engine.limits) }
                    if !directories.isEmpty { tests }
                case .prompts: PromptsEditor(engine: engine)
                case .tools: tools
                }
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
            Text("Turn a tool on under Tools, then start or continue a session. It appears here the first time the agent reports in.").foregroundStyle(Stone.secondary)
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
                        .padding(5).background { if s.status.needsAttention { Circle().fill(coral) } }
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

    private var tools: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Swaypad only shows what each tool reports, and never guesses. Turning one on adds a small entry to that tool’s own settings, after making a backup.").font(.system(size: 13)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 1) { ForEach(engine.agentIntegrations.filter(\.isAvailable)) { integration($0) } }.clipShape(RoundedRectangle(cornerRadius: Radius.panel))
                let missing = engine.agentIntegrations.filter { !$0.isAvailable }
                if !missing.isEmpty { Text("Not found on this Mac: \(missing.map(\.kind.title).formatted(.list(type: .and))).").font(.system(size: 12)).foregroundStyle(Stone.secondary) }
            }
            if engine.agentIntegrations.contains(where: { $0.kind == .t3 && $0.isInstalled }) { folders }
            NewSessionEditor(engine: engine)
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Show how much of your Codex and Antigravity limits is left", isOn: .init(get: { engine.limitsEnabled }, set: { engine.limitsEnabled = $0 })).font(.system(size: 13))
                Text("Asked of the tools themselves, only when you open the agent controls and at most every five minutes.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            }
        }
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
        .padding(14).background(Stone.raised)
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

extension AgentKind { var title: String { name } }
extension AgentStatus {
    var title: String { switch self { case .working: "Working"; case .needsPermission: "Needs permission"; case .needsInput: "Waiting for you"; case .finished: "Finished"; case .failed: "Failed"; case .unknown: "Status not reported" } }
    var symbol: String { switch self { case .working: "circle.dotted"; case .needsPermission: "hand.raised.fill"; case .needsInput: "bubble.left.fill"; case .finished: "checkmark"; case .failed: "xmark"; case .unknown: "questionmark" } }
}


struct UsageList: View {
    let limits: [AgentLimit]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Usage left").font(.system(size: 15, weight: .semibold))
            ForEach(limits) { l in
                HStack(spacing: 12) {
                    Text("\(l.kind.name), \(l.name.map { "\($0), " } ?? "")\(l.window)").frame(width: 220, alignment: .leading).lineLimit(1)
                    Capsule().fill(Stone.line).overlay(alignment: .leading) { Capsule().fill(Stone.text).frame(width: max(5, 160 * l.remaining)) }.frame(width: 160, height: 5).accessibilityHidden(true)
                    Text("\(Int((l.remaining * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
                    if let r = l.resetsAt { Text("resets \(r.formatted(.relative(presentation: .named)))").foregroundStyle(Stone.secondary) }
                }
            }
        }
        .font(.system(size: 13))
    }
}

/// The deck on the left edge, in the order the finger walks it.
struct PromptsEditor: View {
    let engine: any SwaypadEngine
    @State private var openID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Slide to choose one. The guide shows the whole message and where it goes, and only a click sends it. Write \(SavedPrompt.selectionMark) to put the selected text there.").font(.system(size: 13)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 1) { ForEach(engine.prompts) { row($0) } }.clipShape(RoundedRectangle(cornerRadius: Radius.panel))
            HStack {
                Button("Add a prompt", systemImage: "plus") {
                    let new = SavedPrompt(title: "New prompt", text: "")
                    engine.prompts.append(new); openID = new.id
                }
                if engine.prompts != SavedPrompt.defaults {
                    Button("Bring back the originals") { engine.prompts += SavedPrompt.defaults.filter { d in !engine.prompts.contains { $0.id == d.id } } }
                        .disabled(SavedPrompt.defaults.allSatisfy { d in engine.prompts.contains { $0.id == d.id } })
                }
            }
        }
    }

    private func row(_ p: SavedPrompt) -> some View {
        let isOpen = openID == p.id, i = engine.prompts.firstIndex(of: p) ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button { withAnimation(Motion.quick) { openID = isOpen ? nil : p.id } } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(isOpen ? 90 : 0)).foregroundStyle(Stone.secondary)
                        Text(p.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).layoutPriority(1)
                        if !isOpen { Text(p.text).font(.system(size: 12)).foregroundStyle(Stone.secondary).lineLimit(1) }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(isOpen ? "Closes the editor" : "Opens the editor")
                Button("Move up", systemImage: "arrow.up") { engine.prompts.swapAt(i, i - 1) }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(i == 0).help("Move up")
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("", text: edit(p, \.title), prompt: Text("Name on the guide")).textFieldStyle(.roundedBorder).frame(maxWidth: 300).accessibilityLabel("Name on the guide")
                    TextEditor(text: edit(p, \.text)).font(.system(size: 13)).scrollContentBackground(.hidden).padding(8).frame(height: 96)
                        .background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken)).accessibilityLabel("Message")
                    HStack {
                        Picker("Send to", selection: edit(p, \.target)) { Text("The chosen session").tag(SavedPrompt.Target.selected); Text("A new session in its folder").tag(SavedPrompt.Target.newSession) }.tint(Stone.text).fixedSize()
                        Spacer()
                        Button("Delete", role: .destructive) { engine.prompts.removeAll { $0.id == p.id } }
                    }
                }
                .padding(.leading, 20)
            }
        }
        .font(.system(size: 13)).padding(.horizontal, 14).padding(.vertical, 11).background(Stone.raised)
    }

    private func edit<V>(_ p: SavedPrompt, _ path: WritableKeyPath<SavedPrompt, V>) -> SwiftUI.Binding<V> {
        .init(get: { (engine.prompts.first { $0.id == p.id } ?? p)[keyPath: path] },
              set: { v in if let i = engine.prompts.firstIndex(where: { $0.id == p.id }) { engine.prompts[i][keyPath: path] = v } })
    }
}

/// What "New session" on the guide starts.
struct NewSessionEditor: View {
    let engine: any SwaypadEngine
    var body: some View {
        let s = engine.newSession, efforts = NewSessionSettings.efforts(for: s.kind, model: s.model)
        VStack(alignment: .leading, spacing: 10) {
            Text("New sessions").font(.system(size: 15, weight: .semibold))
            Text("Slide down from the middle and click to start one in the chosen session’s folder.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Tool")
                    Picker("Tool", selection: .init(get: { s.kind }, set: { engine.newSession = NewSessionSettings(kind: $0) })) {
                        ForEach(engine.agentIntegrations.filter(\.isAvailable).map(\.kind), id: \.self) { Text($0.title).tag($0) }
                    }.labelsHidden().tint(Stone.text).fixedSize()
                }
                GridRow {
                    Text("Model")
                    TextField("", text: .init(get: { s.model ?? "" }, set: { engine.newSession.model = $0.isEmpty ? nil : $0 }), prompt: Text(s.kind == .t3 ? "provider/model" : "The tool’s own choice")).textFieldStyle(.roundedBorder).frame(width: 220).accessibilityLabel("Model")
                }
                if !efforts.isEmpty {
                    GridRow {
                        Text("Effort")
                        Picker("Effort", selection: .init(get: { s.effort }, set: { engine.newSession.effort = $0 })) {
                            Text("The tool’s own choice").tag(String?.none)
                            ForEach(efforts, id: \.self) { Text($0).tag(String?.some($0)) }
                        }.labelsHidden().tint(Stone.text).fixedSize()
                    }
                }
            }
        }
        .font(.system(size: 13))
    }
}
