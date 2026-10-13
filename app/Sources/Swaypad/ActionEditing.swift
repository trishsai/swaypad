import AppKit
import SwaypadCore
import SwiftUI

struct ActionMenu: View {
    let current: String
    let allowsContinuous: Bool
    let pickContinuous: (ContinuousTarget) -> Void
    let pick: (Control?) -> Void
    /// nil where a menu command makes no sense, as on the ring, which belongs to no app.
    var pickMenuCommand: (() -> Void)?
    var agentActions = AgentAction.allCases

    var body: some View {
        Menu {
            if allowsContinuous {
                Section("Follows your finger") {
                    ForEach(ContinuousTarget.allCases, id: \.self) { t in Button(t.title) { pickContinuous(t) } }
                }
            }
            Section("Do something") {
                Menu("Media") {
                    choice(Control("Play or pause", symbol: "playpause.fill", .media(.playPause)))
                    choice(Control("Next track", symbol: "forward.fill", .media(.next)))
                    choice(Control("Previous track", symbol: "backward.fill", .media(.previous)))
                    choice(Control("Mute microphone", symbol: "mic.slash.fill", .microphone))
                }
                Menu("Window") {
                    choice(Control("Left half", symbol: "rectangle.lefthalf.filled", .window(.left)))
                    choice(Control("Right half", symbol: "rectangle.righthalf.filled", .window(.right)))
                    choice(Control("Fill screen", symbol: "rectangle.fill", .window(.maximize)))
                    choice(Control("Centre", symbol: "rectangle.center.inset.filled", .window(.center)))
                }
                Menu("Coding agents") { ForEach(agentActions, id: \.self) { a in choice(Control(a.title, symbol: a.symbol, .agent(a))) } }
                choice(Control("Screenshot", symbol: "camera.viewfinder", .screenshot))
            }
            Section("Make your own") {
                if let pickMenuCommand { Button("A menu command…", systemImage: "filemenu.and.selection", action: pickMenuCommand) }
                choice(Control(Self.appLabel, symbol: "app.dashed", .openApp(bundleID: "", name: "")), title: "Open an app…")
                choice(Control("Type snippet", symbol: "text.quote", .text("")), title: "Type a snippet…")
                choice(Control("New shortcut", symbol: "command", .keystroke(KeyStroke("", keyCode: 0))), title: "Keyboard shortcut…")
                choice(Control("Run shortcut", symbol: "square.stack.3d.up.fill", .shortcut(name: "")), title: "Shortcuts app, including Focus…")
                choice(Control("Send selection", symbol: "text.append", .sendSelection(shortcut: "")), title: "Send selected text to a Shortcut…")
                choice(Control("Run command", symbol: "terminal", .shell(name: "", command: "", directory: nil), commit: .confirm), title: "Saved command…")
                choice(Control("Open link", symbol: "link", .openURL("")), title: "Open a link…")
                choice(Control("Sequence", symbol: "list.number", .sequence([])), title: "Several steps…")
            }
            Divider()
            Button("Nothing") { pick(nil) }
        } label: { Text(current).foregroundStyle(Stone.text) }
        .menuStyle(.button).buttonStyle(.bordered).tint(Stone.line)
        .frame(maxWidth: 260)
        .accessibilityLabel("Action, \(current)")
    }

    /// The name an "open an app" control has until an app is chosen.
    static let appLabel = "Open app"

    private func choice(_ b: Control, title: String? = nil) -> some View {
        Button(title ?? b.label, systemImage: b.symbol) { pick(b) }
    }
}

struct ActionDetail: View {
    let binding: Control
    let update: (Control) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("Name in the guide") { text(binding.label, "Next tab") { var b = binding; b.label = $0; update(b) } }
            ActionFields(action: binding.action) { action in
                var b = binding
                // Named after the app, unless the user has already given it a name of their own.
                if case .openApp(_, let name) = action {
                    var old = ""
                    if case .openApp(_, let n) = b.action { old = n }
                    if b.label == ActionMenu.appLabel || b.label == old { b.label = name; b.symbol = "app.fill" }
                }
                b.action = action
                update(b)
            }
        }
    }
    private func row<V: View>(_ title: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(title).font(.system(size: 12, weight: .semibold)); v() }
    }
    private func text(_ value: String, _ prompt: String, _ set: @escaping (String) -> Void) -> some View {
        TextField("", text: .init(get: { value }, set: set), prompt: Text(prompt)).textFieldStyle(.roundedBorder).frame(maxWidth: 300).accessibilityLabel("Name in the guide")
    }
}

private struct ActionFields: View {
    let action: Action
    let update: (Action) -> Void

    var body: some View {
        switch action {
        case .keystroke(let k):
            labelled("Shortcut the app receives") { KeyRecorder(stroke: k) { update(.keystroke($0)) } }
        case .menu(let path):
            labelled("Menu command") { Text(path.joined(separator: " › ")).foregroundStyle(Stone.secondary) }
            hint("Pressed by name in the app’s own menu. If the command is greyed out, the guide says so.")
        case .shortcut(let name):
            labelled("Name in the Shortcuts app") { field(name, "Work Focus") { update(.shortcut(name: $0)) } }
            hint("To switch a Focus, make a shortcut with the Set Focus action and enter its name here.")
        case .sendSelection(let name):
            labelled("Send to this shortcut") { field(name, "Summarise text") { update(.sendSelection(shortcut: $0)) } }
            hint("Copies the selection with ⌘C, passes it to the shortcut, then restores your clipboard. Nothing is stored or logged.")
        case .shell(let name, let command, let dir):
            labelled("Command") { field(command, "npm test", mono: true) { update(.shell(name: name, command: $0, directory: dir)) } }
            labelled("Folder") {
                HStack {
                    Text(dir.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Your home folder").foregroundStyle(Stone.secondary).lineLimit(1).truncationMode(.head)
                    Button("Choose…") {
                        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false
                        if p.runModal() == .OK { update(.shell(name: name, command: command, directory: p.url?.path)) }
                    }
                }
            }
        case .openURL(let url):
            labelled("Link") { field(url, "https://example.com") { update(.openURL($0)) } }
        case .openApp(let bundleID, let name):
            AppField(bundleID: bundleID, name: name) { update(.openApp(bundleID: $0, name: $1)) }
        case .text(let snippet):
            labelled("Snippet") {
                TextEditor(text: .init(get: { snippet }, set: { update(.text(Snippet.cleaned($0))) }))
                    .font(.system(size: 13)).scrollContentBackground(.hidden).padding(6).frame(maxWidth: 300, minHeight: 92, maxHeight: 160)
                    .background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
                    .accessibilityLabel("Snippet")
                Text("\(snippet.count) of \(Snippet.limit) characters").font(.system(size: 11)).monospacedDigit().foregroundStyle(Stone.secondary)
            }
            hint("Typed where the insertion point is, without using your clipboard. In some apps a line break sends the message. Nothing is typed into a password field.")
        case .sequence(let steps):
            sequence(steps)
        default: EmptyView()
        }
    }

    private func sequence(_ steps: [Action]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top) {
                    Text("\(i + 1)").monospacedDigit().foregroundStyle(Stone.secondary).frame(width: 16)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(step.title).font(.system(size: 12, weight: .semibold))
                        AnyView(ActionFields(action: step) { var s = steps; s[i] = $0; update(.sequence(s)) })
                    }
                    Spacer(minLength: 0)
                    Button("Remove step \(i + 1)", systemImage: "minus.circle") { var s = steps; s.remove(at: i); update(.sequence(s)) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                }
            }
            Menu("Add step") {
                Button("Keyboard shortcut") { update(.sequence(steps + [.keystroke(KeyStroke("", keyCode: 0))])) }
                Button("Shortcuts app") { update(.sequence(steps + [.shortcut(name: "")])) }
                Button("Saved command") { update(.sequence(steps + [.shell(name: "", command: "", directory: nil)])) }
                Button("Open a link") { update(.sequence(steps + [.openURL("")])) }
                Button("Open an app") { update(.sequence(steps + [.openApp(bundleID: "", name: "")])) }
                Button("Type a snippet") { update(.sequence(steps + [.text("")])) }
                Button("Play or pause") { update(.sequence(steps + [.media(.playPause)])) }
            }
            .frame(width: 130)
            hint("Steps run in order. If one fails, the rest don’t run.")
        }
    }

    private func labelled<V: View>(_ title: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(title).font(.system(size: 12, weight: .semibold)); v() }
    }
    private func hint(_ s: String) -> some View { Text(s).font(.system(size: 12)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true) }
    private func field(_ value: String, _ prompt: String, mono: Bool = false, _ set: @escaping (String) -> Void) -> some View {
        TextField("", text: .init(get: { value }, set: set), prompt: Text(prompt)).font(.system(size: 13, design: mono ? .monospaced : .default)).textFieldStyle(.roundedBorder).frame(maxWidth: 300).accessibilityLabel(prompt)
    }
}

extension Action {
    var title: String {
        switch self {
        case .keystroke(let k): k.display.isEmpty ? "Keyboard shortcut" : "Press \(k.display)"
        case .media: "Media key"; case .window: "Place window"; case .screenshot: "Screenshot"; case .microphone: "Mute microphone"
        case .shortcut: "Shortcuts app"; case .sendSelection: "Send selection"; case .shell: "Saved command"
        case .openURL: "Open a link"; case .openApp(_, let name): name.isEmpty ? "Open an app" : "Open \(name)"; case .text: "Type a snippet"
        case .menu(let path): path.joined(separator: " › "); case .agent(let a): a.title; case .sequence: "Several steps"
        }
    }
}

extension AgentAction {
    var title: String {
        switch self {
        case .nextNeedingAttention: "Next needing you"; case .previousSession: "Previous session"; case .nextSession: "Next session"
        case .openSession: "Open session"; case .openDiff: "Open changes"; case .runSavedTest: "Run saved test"; case .reviewPermission: "Review request"
        case .previousPrompt: "Previous prompt"; case .nextPrompt: "Next prompt"
        case .previousFile: "Previous changed file"; case .nextFile: "Next changed file"
        case .startSession: "New session"; case .lowerEffort: "Lower effort"; case .raiseEffort: "Raise effort"
        }
    }
    var symbol: String {
        switch self {
        case .nextNeedingAttention: "bell.badge.fill"; case .previousSession: "chevron.left"; case .nextSession: "chevron.right"
        case .openSession: "arrow.up.forward.app.fill"; case .openDiff: "plus.forwardslash.minus"; case .runSavedTest: "checkmark.diamond.fill"; case .reviewPermission: "hand.raised.fill"
        case .previousPrompt, .nextPrompt: "text.bubble.fill"
        case .previousFile, .nextFile: "doc.text.fill"
        case .startSession: "plus.rectangle.fill"; case .lowerEffort, .raiseEffort: "gauge.with.dots.needle.50percent"
        }
    }
}

/// Records one shortcut. Listens only while its button is active, and only inside Swaypad's own window.
struct KeyRecorder: View {
    let stroke: KeyStroke
    let set: (KeyStroke) -> Void
    @State private var monitor: Any?

    var body: some View {
        HStack {
            if !stroke.display.isEmpty { KeyCap(text: stroke.display) }
            Button(monitor != nil ? "Press the keys now" : stroke.display.isEmpty ? "Record shortcut" : "Change", action: toggle)
        }
        .onDisappear(perform: stop)
    }

    private func toggle() {
        guard monitor == nil else { return stop() }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53, e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty { stop(); return nil }
            if let stroke = KeyStroke(event: e) { set(stroke); stop() }
            return nil
        }
    }
    private func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
}

/// Everything the app offers in its menus right now, read live and not stored.
struct MenuCommandPicker: View {
    let appName: String
    let load: () async -> [MenuCommand]
    let finish: (MenuCommand?) -> Void
    @State private var commands: [MenuCommand]?
    @State private var query = ""
    @State private var chosen: MenuCommand.ID?

    private var found: [MenuCommand] {
        let words = query.lowercased().split(separator: " ")
        return (commands ?? []).filter { c in let t = c.path.joined(separator: " ").lowercased(); return words.allSatisfy { t.contains($0) } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose a command in \(appName)").font(.system(size: 17, weight: .semibold))
            TextField("", text: $query, prompt: Text("Search menus")).textFieldStyle(.roundedBorder).accessibilityLabel("Search menus")
            Group {
                if commands == nil { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                else if commands?.isEmpty == true {
                    Text("No menus to read. \(appName) has to be open, and Swaypad needs Accessibility, which you can allow in Settings.").foregroundStyle(Stone.secondary).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(12)
                } else if found.isEmpty { Text("Nothing in the menus matches “\(query)”.").foregroundStyle(Stone.secondary).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(12) }
                else {
                    List(found, selection: $chosen) { c in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(c.path.last ?? "")
                                Text(c.path.dropLast().joined(separator: " › ")).font(.system(size: 11)).foregroundStyle(Stone.secondary)
                            }
                            Spacer()
                            if let k = c.shortcut { Text(k.display).foregroundStyle(Stone.secondary) }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(height: 300).background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
            HStack {
                Spacer()
                Button("Cancel") { finish(nil) }.keyboardShortcut(.cancelAction)
                Button("Use this") { finish(commands?.first { $0.id == chosen }) }.keyboardShortcut(.defaultAction).disabled(chosen == nil)
            }
        }
        .font(.system(size: 13)).padding(20).frame(width: 460)
        .task { commands = await load() }
    }
}
