import SwaypadCore
import SwiftUI
import UniformTypeIdentifiers

struct ControlsPane: View {
    let engine: any SwaypadEngine
    @Bindable var nav: Navigation
    @State private var importing = false
    @State private var asking = false

    private var selected: Profile? { engine.profiles.first { $0.id == nav.profileID } ?? engine.profiles.first }

    var body: some View {
        HStack(spacing: 0) {
            list.frame(width: 216)
            Divider()
            VStack(spacing: 0) {
                ForEach(engine.proposals) { suggestion($0) }
                if nav.profileID == Ring.listID {
                    RingEditor(engine: engine) { nav.problem = LayoutFile.share("Ring") { try engine.exportRing() } }
                } else if let selected {
                    if let choice = BuiltInProfiles.terminalChoice(for: selected.id) { terminalKeys(choice) }
                    ProfileEditor(engine: engine, profile: selected).id("\(selected.id) \(selected.bundleIDs) \(engine.proposals.count)")
                }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Import…", systemImage: "square.and.arrow.down") { importing = true }.help("Import profiles from a file")
                Button("Export…", systemImage: "square.and.arrow.up", action: export).help("Export every profile to a file")
                Button("Ask an agent…", systemImage: "sparkles") { asking = true }.help("Let your coding agent suggest a layout")
                Menu("New profile", systemImage: "plus") { newProfileMenu }.help("Make a profile for an open app")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, LayoutFile.type]) { result in
            do { nav.openLayout(try result.get(), in: engine) }
            catch { nav.problem = error.localizedDescription }
        }
        .alert("Couldn’t use that file", isPresented: .init(get: { nav.problem != nil }, set: { if !$0 { nav.problem = nil } })) {} message: { Text(nav.problem ?? "") }
        .sheet(item: $nav.review) { p in
            // Escape or closing the sheet decides nothing: it stays waiting.
            ProposalReview(proposal: p, later: { nav.review = nil }) { accepted in
                accepted ? engine.accept(p) : engine.reject(p)
                if accepted, let added = p.profiles.first { nav.profileID = engine.profiles.last { $0.name == added.name }?.id }
                else if accepted, p.ring != nil { nav.profileID = Ring.listID }
                nav.review = nil
            }
        }
        .sheet(isPresented: $asking) { AskAgent { asking = false } }
    }

    private func suggestion(_ p: ProfileProposal) -> some View {
        let names = p.profiles.map(\.name) + (p.ring == nil ? [] : ["the ring"])
        return HStack(spacing: 12) {
            Image(systemName: p.file == nil ? "sparkles" : "doc.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.deep).frame(width: 28, height: 28).background(Circle().fill(lamp))
            VStack(alignment: .leading, spacing: 2) {
                Text(p.file.map { "\($0) has a layout for \(names.formatted(.list(type: .and)))" } ?? "An agent suggests a layout for \(names.formatted(.list(type: .and)))")
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text("Nothing changes until you accept it.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            }
            Spacer(minLength: 12)
            Button("Review") { nav.review = p }
        }
        .padding(12).background(RoundedRectangle(cornerRadius: Radius.panel).fill(Stone.raised)).padding([.horizontal, .top], 16)
    }

    /// Which of its two layouts a terminal uses. The user says when Claude Code is what runs there.
    private func terminalKeys(_ choice: BuiltInProfiles.TerminalChoice) -> some View {
        let claudeCode = SwiftUI.Binding(get: { choice.usesClaudeCode(engine.profiles) }, set: { on in
            guard let layout = engine.profiles.first(where: { $0.id == choice.claudeCode }) else { return }
            engine.save(choice.switching(layout, on: on))
            nav.profileID = on ? choice.claudeCode : choice.terminal.id
        })
        return Picker("Use in \(choice.terminal.name)", selection: claudeCode) {
            Text("Terminal keys").tag(false)
            Text("Claude Code keys").tag(true)
        }
        .pickerStyle(.segmented).fixedSize().font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading).padding([.horizontal, .top], 28)
    }

    private var list: some View {
        List(selection: .init(get: { nav.profileID == Ring.listID ? Ring.listID : selected?.id }, set: { nav.profileID = $0 })) {
            HStack(spacing: 8) {
                Image(systemName: "circle.dotted").font(.system(size: 14, weight: .medium)).foregroundStyle(Stone.secondary).frame(width: 18, height: 18).accessibilityHidden(true)
                Text("Ring")
                Spacer(minLength: 4)
                if engine.activeProfile.id == Ring.listID {
                    Circle().fill(lamp).frame(width: 7, height: 7).accessibilityLabel("In use now").help("In use now")
                }
            }
            .tag(Ring.listID)
            ForEach(Mode.allCases, id: \.self) { mode in
                let group = engine.profiles.filter { $0.mode == mode }
                if !group.isEmpty {
                    Section(mode.title) {
                        ForEach(group) { p in
                            HStack(spacing: 8) {
                                AppIcon(bundleID: p.bundleIDs.first ?? BuiltInProfiles.terminalChoice(for: p.id)?.terminal.bundleIDs.first, mode: p.mode)
                                Text(p.name).lineLimit(2)
                                Spacer(minLength: 4)
                                if p.id == engine.activeProfile.id {
                                    Circle().fill(lamp).frame(width: 7, height: 7).accessibilityLabel("In use now").help("In use now")
                                }
                            }
                            .tag(p.id)
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar).scrollContentBackground(.hidden)
    }

    @ViewBuilder private var newProfileMenu: some View {
        let taken = Set(engine.profiles.flatMap(\.bundleIDs))
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier.map { !taken.contains($0) } == true }
        if apps.isEmpty { Text("Open the app first, then come back here") }
        ForEach(apps, id: \.processIdentifier) { app in
            Button(app.localizedName ?? app.bundleIdentifier!) {
                let base = engine.profiles.first { $0.bundleIDs.isEmpty } ?? engine.activeProfile
                // Starts from the system controls, so a new profile is useful before it is edited.
                let p = Profile(id: UUID().uuidString, name: app.localizedName ?? "New profile", mode: .custom, bundleIDs: [app.bundleIdentifier!], centre: base.centre, edges: base.edges, click: base.click)
                engine.save(p); nav.profileID = p.id
            }
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Swaypad profiles.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try engine.exportProfiles(engine.profiles.map(\.id)).write(to: url, options: .atomic) } catch { nav.problem = error.localizedDescription }
    }
}

/// The layout drawn as it would be on the guide, with everything it could run spelled out. Both a
/// suggestion and an opened file come here, and nothing is saved until Accept.
struct ProposalReview: View {
    let proposal: ProfileProposal
    var later: () -> Void = {}
    let finish: (Bool) -> Void
    @State private var page = 0

    /// Each layout, then the ring if there is one.
    private var names: [String] { proposal.profiles.map(\.name) + (proposal.ring == nil ? [] : ["Ring"]) }

    var body: some View {
        let index = min(page, names.count - 1)
        VStack(alignment: .leading, spacing: 14) {
            Text(proposal.ring != nil && proposal.profiles.isEmpty ? "Use this ring?" : "Use this layout?").font(.system(size: 17, weight: .semibold))
            if let file = proposal.file { Text("From \(file)").font(.system(size: 13)).foregroundStyle(Stone.secondary).lineLimit(1).truncationMode(.middle) }
            if names.count > 1 {
                Picker("Show", selection: $page) { ForEach(names.indices, id: \.self) { Text(names[$0]).tag($0) } }.tint(Stone.text).fixedSize()
            } else { Text(names.first ?? "").foregroundStyle(Stone.secondary) }
            Group {
                if proposal.profiles.indices.contains(index) { FieldView(profile: proposal.profiles[index], state: FieldState()) }
                else if let ring = proposal.ring { RingView(state: Self.state(ring)) }
            }
            .padding(.vertical, 8).frame(maxWidth: .infinity)
            if proposal.ring != nil { Text("Accepting replaces your ring with this one.").font(.system(size: 13)) }
            if !proposal.runs.isEmpty {
                Text("It can run, type and press these. Only accept it if you recognise all of them:").font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                ScrollView { Text(proposal.runs.joined(separator: "\n")).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10) }
                    .frame(height: 130).background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
            }
            HStack {
                Button("Decline", role: .destructive) { finish(false) }
                Spacer()
                Button("Not now", action: later).keyboardShortcut(.cancelAction)
                Button("Accept") { finish(true) }.keyboardShortcut(proposal.runs.isEmpty && proposal.ring == nil ? .defaultAction : nil)
            }
        }
        .padding(20).frame(width: 440)
    }

    private static func state(_ ring: Ring) -> FieldState {
        var state = FieldState()
        state.ring = RingState(slots: ring.slots)
        return state
    }
}

/// Hands the user's own agent what it needs to know. Swaypad itself sends nothing anywhere.
private struct AskAgent: View {
    let close: () -> Void
    @State private var wish = ""
    @State private var copied = false
    private var text: String {
        let tool = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/swaypad").path
        return "Suggest a trackpad layout for Swaypad. What I want: \(wish.isEmpty ? "a layout for the app I use most" : wish)\n\nRun \(Shell.quote(tool)) --help first and follow it. Use only shortcuts you have checked. Send the layout with `layout propose`. I will review it in Swaypad before anything changes."
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ask your coding agent for a layout").font(.system(size: 17, weight: .semibold))
            Text("Say what you want, copy the message and paste it into any coding agent on this Mac. Its suggestion shows up here for you to accept or decline.").font(.system(size: 13)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("", text: $wish, prompt: Text("Blender: orbit on the left edge, frames along the bottom"), axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(2...4).accessibilityLabel("What you want")
            Text(text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10).background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
            HStack {
                Spacer()
                Button("Close", action: close).keyboardShortcut(.cancelAction)
                Button(copied ? "Copied" : "Copy message") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string); copied = true }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 480).onChange(of: wish) { copied = false }
    }
}

extension Mode {
    var title: String {
        switch self {
        case .system: "System"; case .browser: "Browsers"; case .code: "Code and data"; case .creative: "Creative"
        case .meeting: "Meetings"; case .agents: "Coding agents"; case .custom: "Yours"
        }
    }
    var symbol: String {
        switch self {
        case .system: "macbook"; case .browser: "safari"; case .code: "chevron.left.forwardslash.chevron.right"; case .creative: "paintbrush.pointed"
        case .meeting: "video"; case .agents: "terminal"; case .custom: "slider.horizontal.3"
        }
    }
}

struct AppIcon: View {
    var bundleID: String?
    var mode: Mode
    var body: some View {
        Group {
            if let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: mode.symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Stone.secondary)
            }
        }
        .frame(width: 18, height: 18).accessibilityHidden(true)
    }
}
