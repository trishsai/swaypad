import AppKit
import SwaypadCore
import SwiftUI

struct ActionMenu: View {
    let current: String
    let allowsContinuous: Bool
    let pickContinuous: (ContinuousTarget) -> Void
    let pick: (Control?) -> Void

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
                }
                Menu("Window") {
                    choice(Control("Left half", symbol: "rectangle.lefthalf.filled", .window(.left)))
                    choice(Control("Right half", symbol: "rectangle.righthalf.filled", .window(.right)))
                    choice(Control("Fill screen", symbol: "rectangle.fill", .window(.maximize)))
                    choice(Control("Centre", symbol: "rectangle.center.inset.filled", .window(.center)))
                }
                Menu("Coding agents") { ForEach(AgentAction.allCases, id: \.self) { a in choice(Control(a.title, symbol: a.symbol, .agent(a))) } }
                choice(Control("Screenshot", symbol: "camera.viewfinder", .screenshot))
            }
            Section("Make your own") {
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
            ActionFields(action: binding.action) { var b = binding; b.action = $0; update(b) }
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
        case .media: "Media key"; case .window: "Place window"; case .screenshot: "Screenshot"
        case .shortcut: "Shortcuts app"; case .sendSelection: "Send selection"; case .shell: "Saved command"
        case .openURL: "Open a link"; case .agent(let a): a.title; case .sequence: "Several steps"
        }
    }
}

extension AgentAction {
    var title: String {
        switch self {
        case .nextNeedingAttention: "Next needing you"; case .previousSession: "Previous session"; case .nextSession: "Next session"
        case .openSession: "Open session"; case .openDiff: "Open changes"; case .runSavedTest: "Run saved test"; case .reviewPermission: "Review request"
        }
    }
    var symbol: String {
        switch self {
        case .nextNeedingAttention: "bell.badge.fill"; case .previousSession: "chevron.left"; case .nextSession: "chevron.right"
        case .openSession: "arrow.up.forward.app.fill"; case .openDiff: "plus.forwardslash.minus"; case .runSavedTest: "checkmark.diamond.fill"; case .reviewPermission: "hand.raised.fill"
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
            let f = e.modifierFlags
            let name = Self.names[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "").uppercased()
            let display = (f.contains(.control) ? "⌃" : "") + (f.contains(.option) ? "⌥" : "") + (f.contains(.shift) ? "⇧" : "") + (f.contains(.command) ? "⌘" : "") + name
            set(KeyStroke(display, keyCode: e.keyCode, command: f.contains(.command), shift: f.contains(.shift), option: f.contains(.option), control: f.contains(.control)))
            stop()
            return nil
        }
    }
    private func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    private static let names: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑", 116: "Page Up", 121: "Page Down", 115: "Home", 119: "End", 96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 118: "F4", 120: "F2", 122: "F1", 103: "F11", 109: "F10", 111: "F12"]
}
