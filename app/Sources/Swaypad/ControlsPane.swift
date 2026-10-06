import SwaypadCore
import SwiftUI
import UniformTypeIdentifiers

struct ControlsPane: View {
    let engine: any SwaypadEngine
    @Bindable var nav: Navigation
    @State private var importing = false
    @State private var pendingImport: [Profile] = []
    @State private var problem: String?
    @State private var reviewing: ProfileProposal?
    @State private var asking = false

    private var selected: Profile? { engine.profiles.first { $0.id == nav.profileID } ?? engine.profiles.first }

    var body: some View {
        HStack(spacing: 0) {
            list.frame(width: 216)
            Divider()
            VStack(spacing: 0) {
                ForEach(engine.proposals) { suggestion($0) }
                if let selected {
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
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                pendingImport = try engine.importProfiles(Data(contentsOf: url))
            } catch { problem = error.localizedDescription }
        }
        .alert("Couldn’t use that file", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) {} message: { Text(problem ?? "") }
        .sheet(item: $reviewing) { p in
            ProposalReview(proposal: p) { accepted in
                accepted ? engine.accept(p) : engine.reject(p)
                reviewing = nil
            }
        }
        .sheet(isPresented: $asking) { AskAgent { asking = false } }
        .sheet(isPresented: .init(get: { !pendingImport.isEmpty }, set: { if !$0 { pendingImport = [] } })) {
            ImportReview(profiles: pendingImport) { accepted in
                if accepted { pendingImport.forEach(engine.save); nav.profileID = pendingImport.first?.id }
                pendingImport = []
            }
        }
    }

    private func suggestion(_ p: ProfileProposal) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.deep).frame(width: 28, height: 28).background(Circle().fill(lamp))
            VStack(alignment: .leading, spacing: 2) {
                Text("An agent suggests a layout for \(p.profiles.map(\.name).formatted(.list(type: .and)))").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text("Nothing changes until you accept it.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            }
            Spacer(minLength: 12)
            Button("Review") { reviewing = p }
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
        List(selection: .init(get: { selected?.id }, set: { nav.profileID = $0 })) {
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
        do { try engine.exportProfiles(engine.profiles.map(\.id)).write(to: url, options: .atomic) } catch { problem = error.localizedDescription }
    }
}

/// Imported profiles can press keys and run commands, so the file is shown before it is saved.
private struct ImportReview: View {
    let profiles: [Profile]
    let finish: (Bool) -> Void
    private var commands: [String] { ProfileProposal.runs(in: profiles) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Import \(profiles.count) profile\(profiles.count == 1 ? "" : "s")?").font(.system(size: 17, weight: .semibold))
            Text(profiles.map(\.name).joined(separator: ", ")).foregroundStyle(Stone.secondary)
            if !commands.isEmpty {
                Text("This file runs commands or opens links. Only import it if you recognise all of them:")
                ScrollView { Text(commands.joined(separator: "\n")).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10) }
                    .frame(maxHeight: 160).background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
            }
            HStack { Spacer(); Button("Cancel") { finish(false) }.keyboardShortcut(.cancelAction); Button("Import") { finish(true) }.keyboardShortcut(commands.isEmpty ? .defaultAction : nil) }
        }
        .padding(20).frame(width: 440)
    }
}

/// The suggested layout drawn as it would be on the guide, with everything it could run spelled out.
struct ProposalReview: View {
    let proposal: ProfileProposal
    let finish: (Bool) -> Void
    @State private var index = 0
    var body: some View {
        let profile = proposal.profiles[min(index, proposal.profiles.count - 1)]
        VStack(alignment: .leading, spacing: 14) {
            Text("Use this layout?").font(.system(size: 17, weight: .semibold))
            if proposal.profiles.count > 1 {
                Picker("Profile", selection: $index) { ForEach(proposal.profiles.indices, id: \.self) { Text(proposal.profiles[$0].name).tag($0) } }.tint(Stone.text).fixedSize()
            } else { Text(profile.name).foregroundStyle(Stone.secondary) }
            FieldView(profile: profile, state: FieldState()).padding(.vertical, 8).frame(maxWidth: .infinity)
            if !proposal.runs.isEmpty {
                Text("It can run these. Only accept it if you recognise all of them:").font(.system(size: 13))
                ScrollView { Text(proposal.runs.joined(separator: "\n")).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10) }
                    .frame(maxHeight: 140).background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
            }
            HStack {
                Button("Decline", role: .destructive) { finish(false) }
                Spacer()
                Button("Accept") { finish(true) }.keyboardShortcut(proposal.runs.isEmpty ? .defaultAction : nil)
            }
        }
        .padding(20).frame(width: 440)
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
