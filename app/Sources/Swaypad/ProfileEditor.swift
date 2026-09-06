import SwaypadCore
import SwiftUI

/// You edit the same field you use. Pick a direction, choose what it does. There is no grid.
struct ProfileEditor: View {
    let engine: any SwaypadEngine
    @State private var draft: Profile
    @State private var slot: EditorSlot = .rightEdge
    /// Which end of an edge fader is being edited when it holds two opposed actions.
    @State private var positiveEnd = true
    @State private var browsingMenus = false
    @State private var problem: String?

    init(engine: any SwaypadEngine, profile: Profile) {
        self.engine = engine
        _draft = State(initialValue: profile)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PaneHeader(title: draft.name, detail: appliesTo) {
                    HStack {
                    Button("Share this layout…") { problem = LayoutFile.share(draft.name) { try engine.exportProfiles([draft.id]) } }
                        .help("Save this layout to a file you can give someone")
                    if draft.mode == .custom {
                        Button("Delete", role: .destructive) { engine.delete(draft.id) }
                    } else {
                        Button("Reset") { engine.resetToBuiltIn(draft.id); if let p = engine.profiles.first(where: { $0.id == draft.id }) { draft = p } }
                            .help("Put this profile back to the way it shipped")
                    }
                    }
                }
                HStack(alignment: .top, spacing: 28) {
                    VStack(spacing: 18) {
                        FieldView(profile: draft, state: FieldState(), selection: slot) { slot = $0 }
                            .padding(.bottom, 6)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Finger travel")
                                Spacer()
                                Text(draft.sensitivity < 0.85 ? "Longer" : draft.sensitivity > 1.2 ? "Shorter" : "Normal").foregroundStyle(Stone.secondary)
                            }
                            Slider(value: change(\.sensitivity), in: 0.5...2).accessibilityLabel("Finger travel for \(draft.name)")
                        }
                        .font(.system(size: 12)).frame(width: FieldView.size.width)
                        if draft.centre.canBeFree {
                            Toggle("Slide both ways without lifting", isOn: .init(get: { draft.centre.free == true }, set: { draft.centre.free = $0 ? true : nil }))
                                .toggleStyle(.checkbox).font(.system(size: 12)).frame(width: FieldView.size.width, alignment: .leading)
                                .help("The middle can change between up and down and left and right in one slide")
                        }
                    }
                    inspector.frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(engine.conflicts(for: draft)) { ConflictRow(conflict: $0) }
            }
            .padding(28)
        }
        .onChange(of: draft) { _, new in engine.save(new) }
        .alert("Couldn’t save the file", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) {} message: { Text(problem ?? "") }
        .sheet(isPresented: $browsingMenus) {
            MenuCommandPicker(appName: draft.bundleIDs.isEmpty ? engine.frontAppName : draft.name, load: { await engine.menuCommands(for: draft.bundleIDs.first { id in !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty } ?? draft.bundleIDs.first) }) { c in
                if let c { set(Control(c.path.last ?? "Menu command", symbol: "filemenu.and.selection", .menu(path: c.path))) }
                browsingMenus = false
            }
        }
    }

    /// The agent layer has no app of its own: Shift opens it anywhere.
    private var isShiftLayer: Bool { draft.mode == .agents && draft.bundleIDs.isEmpty }

    private var appliesTo: String {
        if isShiftLayer { return "Used in any app while you hold Shift too." }
        if let choice = BuiltInProfiles.terminalChoice(for: draft.id) {
            let claudeCode = choice.usesClaudeCode(engine.profiles)
            if draft.id == choice.claudeCode, !claudeCode { return "Off. Choose Claude Code keys above to use it in \(choice.terminal.name)." }
            if draft.id == choice.terminal.id, claudeCode { return "Off. \(choice.terminal.name) is using the Claude Code keys." }
        }
        if draft.bundleIDs.isEmpty { return "Used in any app that has no profile of its own." }
        let names = draft.bundleIDs.compactMap { id in NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } }
        return names.isEmpty ? "None of the apps for this profile are installed." : "Used while \(names.formatted(.list(type: .or))) is in front."
    }

    private func change<V>(_ path: WritableKeyPath<Profile, V>) -> SwiftUI.Binding<V> {
        .init(get: { draft[keyPath: path] }, set: { draft[keyPath: path] = $0 })
    }

    // MARK: Inspector

    /// The axis this slot lives on, and which end of it.
    private var axis: FieldAxis? {
        get {
            switch slot {
            case .up, .down: draft.centre.vertical
            case .left, .right: draft.centre.horizontal
            case .click: nil
            default: draft.edges[slot.area]
            }
        }
        nonmutating set {
            switch slot {
            case .up, .down: draft.centre.vertical = newValue
            case .left, .right: draft.centre.horizontal = newValue
            case .click: break
            default: draft.edges[slot.area] = newValue
            }
        }
    }
    private var isEdge: Bool { slot.area != .centre }
    private var isPositive: Bool { isEdge ? positiveEnd : slot == .up || slot == .right }

    private var continuous: ContinuousTarget? { if case .continuous(let t)? = axis { t } else { nil } }

    private var binding: Control? {
        if slot == .click { return draft.click }
        guard case .pair(let n, let p)? = axis else { return nil }
        return isPositive ? p : n
    }

    private func set(_ c: Control?) {
        if slot == .click { draft.click = c; return }
        var pair: (Control?, Control?) = (nil, nil)
        if case .pair(let n, let p)? = axis { pair = (n, p) }
        if isPositive { pair.1 = c } else { pair.0 = c }
        axis = pair.0 == nil && pair.1 == nil ? nil : .pair(negative: pair.0, positive: pair.1)
    }

    private func setContinuous(_ t: ContinuousTarget) { axis = .continuous(t) }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 16) {
            sentence
            if isEdge, continuous == nil {
                Picker("Direction", selection: $positiveEnd) {
                    Text(slot.area.isVertical ? "Slide up" : "Slide right").tag(true)
                    Text(slot.area.isVertical ? "Slide down" : "Slide left").tag(false)
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 220)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Action").font(.system(size: 12, weight: .semibold))
                ActionMenu(current: continuous.map(\.title) ?? binding?.label ?? "Nothing", allowsContinuous: slot != .click,
                           pickContinuous: setContinuous, pick: set) { browsingMenus = true }
            }
            if let binding {
                ActionDetail(binding: binding) { set($0) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("When it runs").font(.system(size: 12, weight: .semibold))
                    if slot == .click {
                        Text("As soon as you click.").foregroundStyle(Stone.secondary)
                    } else {
                        Picker("When it runs", selection: .init(get: { binding.commit }, set: { var b = binding; b.commit = $0; set(b) })) {
                            Text("As you move, once per notch").tag(Commit.step)
                            Text("When you release the key").tag(Commit.release)
                            Text("After a click to confirm").tag(Commit.confirm)
                        }
                        .labelsHidden().pickerStyle(.radioGroup)
                    }
                }
            } else if let continuous {
                Text(continuous == .volume ? "Follows your finger and shows the real output level." : "Steps the brightness keys. macOS doesn’t publish a reading for built-in displays, so the guide counts steps instead of showing a percentage.")
                    .foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 13))
    }

    /// Trigger, action and target in one readable line.
    private var sentence: some View {
        let terminal = BuiltInProfiles.terminalChoice(for: draft.id)?.terminal
        let app = terminal?.name ?? (isShiftLayer ? "any app" : draft.bundleIDs.isEmpty ? "any other app" : draft.name)
        let move = switch slot {
        case .click: "click"
        case .up, .down, .left, .right: "slide \(slot.rawValue) from the middle"
        default: "slide along the \(slot.area.rawValue) edge"
        }
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) { Text("Hold"); KeyCap(text: engine.activationKey.glyph); if isShiftLayer { KeyCap(text: "⇧") } }
                Text("then \(move)")
            }
            Text(continuous?.title ?? binding?.label ?? "Nothing happens").font(.system(size: 17, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) { AppIcon(bundleID: terminal?.bundleIDs.first ?? draft.bundleIDs.first, mode: draft.mode); Text("in \(app)") }.foregroundStyle(Stone.secondary)
        }
    }
}

extension ContinuousTarget {
    var title: String { self == .volume ? "Volume" : "Brightness" }
}

struct ConflictRow: View {
    let conflict: Conflict
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: conflict.severity == .info ? "info.circle" : "exclamationmark.triangle.fill").font(.system(size: 14, weight: .semibold)).frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                Text(conflict.title).font(.system(size: 13, weight: .semibold))
                Text(conflict.detail).font(.system(size: 12)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let url = conflict.settingsURL { Button("Open Settings") { NSWorkspace.shared.open(url) }.controlSize(.small) }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Radius.panel).fill(Stone.raised))
        .accessibilityElement(children: .combine)
    }
}
