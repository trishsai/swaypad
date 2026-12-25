import SwaypadCore
import SwiftUI
import UniformTypeIdentifiers

struct ControlsPane: View {
    let engine: any SwaypadEngine
    @Bindable var nav: Navigation
    @State private var importing = false
    @State private var pendingImport: [Profile] = []
    @State private var problem: String?

    private var selected: Profile? { engine.profiles.first { $0.id == nav.profileID } ?? engine.profiles.first }

    var body: some View {
        HStack(spacing: 0) {
            list.frame(width: 216)
            Divider()
            if let selected {
                ProfileEditor(engine: engine, profile: selected).id(selected.id)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Import…", systemImage: "square.and.arrow.down") { importing = true }.help("Import profiles from a file")
                Button("Export…", systemImage: "square.and.arrow.up", action: export).help("Export every profile to a file")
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
        .sheet(isPresented: .init(get: { !pendingImport.isEmpty }, set: { if !$0 { pendingImport = [] } })) {
            ImportReview(profiles: pendingImport) { accepted in
                if accepted { pendingImport.forEach(engine.save); nav.profileID = pendingImport.first?.id }
                pendingImport = []
            }
        }
    }

    private var list: some View {
        List(selection: .init(get: { selected?.id }, set: { nav.profileID = $0 })) {
            ForEach(Mode.allCases, id: \.self) { mode in
                let group = engine.profiles.filter { $0.mode == mode }
                if !group.isEmpty {
                    Section(mode.title) {
                        ForEach(group) { p in
                            HStack(spacing: 8) {
                                AppIcon(bundleID: p.bundleIDs.first, mode: p.mode)
                                Text(p.name).lineLimit(1)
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
    private var commands: [String] {
        func inside(_ a: Action) -> [String] {
            switch a {
            case .shell(_, let c, _): [c]
            case .openURL(let u): [u]
            case .sequence(let s): s.flatMap(inside)
            default: []
            }
        }
        return profiles.flatMap { p in
            let axes = [p.centre.vertical, p.centre.horizontal, p.edges.left, p.edges.right, p.edges.top, p.edges.bottom].compactMap { $0 }
            let pairs = axes.flatMap { axis -> [Control] in if case .pair(let a, let b) = axis { [a, b].compactMap { $0 } } else { [] } }
            return (pairs + [p.click].compactMap { $0 }).flatMap { inside($0.action) }
        }
    }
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
