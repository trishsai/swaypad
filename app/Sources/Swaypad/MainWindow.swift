import SwaypadCore
import SwiftUI

enum Pane: String, CaseIterable, Identifiable {
    case controls = "Controls", agents = "Agents", why = "Why didn’t it work?", settings = "Settings"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .controls: "rectangle.and.hand.point.up.left"
        case .agents: "terminal"
        case .why: "questionmark.circle"
        case .settings: "slider.horizontal.3"
        }
    }
}

@MainActor @Observable
final class Navigation {
    var pane: Pane = .controls
    var profileID: String?
    var agentsTab = AgentsTab.sessions
    var isTutorialOpen = false
    var reviewing: AgentSession?
    /// A layout change on the review sheet, and why a file could not get there.
    var review: ProfileProposal?
    var problem: String?
}

struct MainWindow: View {
    let engine: any SwaypadEngine
    @Bindable var nav: Navigation

    var body: some View {
        NavigationSplitView {
            List(selection: SwiftUI.Binding<Pane?>(get: { nav.pane }, set: { if let p = $0 { nav.pane = p } })) {
                ForEach(Pane.allCases) { pane in
                    Label(pane.rawValue, systemImage: pane.symbol).tag(pane)
                        .badge(pane == .agents ? engine.sessions.filter(\.status.needsAttention).count : pane == .controls ? engine.proposals.count : 0)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
            .safeAreaInset(edge: .bottom) { PauseControl(engine: engine).padding(12) }
        } detail: {
            Group {
                switch nav.pane {
                case .controls: ControlsPane(engine: engine, nav: nav)
                case .agents: AgentsPane(engine: engine, nav: nav)
                case .why: WhyPane(engine: engine, nav: nav)
                case .settings: SettingsPane(engine: engine, nav: nav)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Stone.window)
        }
        .foregroundStyle(Stone.text)
        .tint(Ink.level)
        .frame(minWidth: 920, minHeight: 600)
        // A layout file dropped anywhere on the window goes to the review.
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(LayoutFile.accepts)
            files.forEach { nav.openLayout($0, in: engine) }
            return !files.isEmpty
        }
        .sheet(isPresented: $nav.isTutorialOpen) { Tutorial(engine: engine) { nav.isTutorialOpen = false } }
    }
}

struct PauseControl: View {
    let engine: any SwaypadEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: .init(get: { !engine.isPaused }, set: { engine.isPaused = !$0 })) {
                Text(engine.isPaused ? "Paused" : "Swaypad is on").font(.system(size: 13, weight: .semibold))
            }
            .toggleStyle(.switch).controlSize(.small)
            Text(engine.isPaused ? "Your trackpad is completely normal." : "⌃⌥⌘Esc turns it off from anywhere.")
                .font(.system(size: 11)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension ActivationKey {
    var name: String {
        switch self {
        case .globe: "Globe"
        case .rightOption: "right Option"
        case .controlOption: "Control and Option"
        case .hotKey: "⌃⌥Space"
        }
    }
    var glyph: String {
        switch self { case .globe: "🌐︎ fn"; case .rightOption: "⌥ right"; case .controlOption: "⌃ ⌥"; case .hotKey: "⌃ ⌥ space" }
    }
}

struct KeyCap: View {
    var text: String
    var body: some View {
        Text(text).font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(Stone.raised).shadow(color: .black.opacity(0.22), radius: 0.5, y: 1))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Stone.line, lineWidth: 0.5))
    }
}

struct PaneHeader<Trailing: View>: View {
    var title: String
    var detail: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 22, weight: .semibold)).tracking(-0.3).accessibilityAddTraits(.isHeader)
                Text(detail).font(.system(size: 13)).foregroundStyle(Stone.secondary).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 520, alignment: .leading)
            }
            Spacer(minLength: 16)
            trailing
        }
    }
}
