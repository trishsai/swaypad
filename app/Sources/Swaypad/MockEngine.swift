import AppKit
import Observation
import SwiftUI
import SwaypadCore

/// Fixed data for design snapshots. Never used in the running app.
@MainActor @Observable
final class MockEngine: SwaypadEngine {
    var isPaused = false
    var isHeld = false
    var field = FieldState()
    var activeProfile: Profile { profiles[0] }
    var frontAppName = "Music"
    var frontBundleID: String? = "com.apple.Music"
    var anchor = CGPoint.zero
    var hasAccessibility = false
    func requestAccessibility() {}
    var activationKey = ActivationKey.rightOption
    var globalSensitivity = 1.0
    var leftHanded = false
    var hapticsEnabled = true
    var profiles = BuiltInProfiles.all
    func save(_ p: Profile) { if let i = profiles.firstIndex(where: { $0.id == p.id }) { profiles[i] = p } else { profiles.append(p) } }
    func resetToBuiltIn(_ id: String) {}
    func delete(_ id: String) { profiles.removeAll { $0.id == id } }
    func exportProfiles(_ ids: [String]) throws -> Data { Data() }
    func importProfiles(_ data: Data) throws -> [Profile] { [] }
    var ring = BuiltInProfiles.ring
    func save(_ r: Ring) { ring = r }
    func resetRing() { ring = BuiltInProfiles.ring }
    func exportRing() throws -> Data { Data() }
    func openLayout(_ data: Data, file name: String) throws -> ProfileProposal { throw ProfileError("Not in the snapshot engine.") }
    func conflicts(for p: Profile) -> [Conflict] { [.init(id: "access", severity: .blocking, title: "Some controls here need Accessibility", detail: "Shortcuts, media and brightness keys and window moves do nothing until you allow it.", settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"))] }
    var systemConflicts: [Conflict] = []
    var records: [GestureRecord] = [
        .init(profileName: "Safari", appName: "Safari", label: "Forward", outcome: .blocked, explanation: "Safari has nothing to go forward to, so its Forward command is switched off right now."),
        .init(profileName: "Safari", appName: "Safari", label: "Next tab", outcome: .fired, explanation: "Sent ⌃⇥ twice."),
        .init(profileName: "Everywhere", appName: "Finder", label: "Next track", outcome: .cancelled, explanation: "You moved back to the middle before releasing the key."),
    ]
    func clearRecords() { records = [] }
    var sessions: [AgentSession] = [
        .init(id: "1", kind: .claudeCode, project: "Lighthouse", directory: "/p/Lighthouse", status: .needsPermission, summary: "Wants to run a command", updatedAt: .now - 40, source: "Claude Code hook", permissionDetail: "Bash\nnpm run migrate -- --dry-run"),
        .init(id: "2", kind: .codex, project: "Atlas", directory: "/p/Atlas", status: .finished, summary: "Turn finished", updatedAt: .now - 400, source: "Codex hook"),
        .init(id: "3", kind: .t3, project: "Orchard", directory: "/p/Orchard", status: .working, summary: "Running", updatedAt: .now - 5, source: "t3 command"),
    ]
    var selectedSessionID: String? = "1"
    func open(_ s: AgentSession) {}
    func openDiff(_ s: AgentSession) {}
    var agentIntegrations: [AgentIntegration] = [
        .init(kind: .claudeCode, isInstalled: true, capability: "Capability text from the engine.", limitation: "Limitation text from the engine."),
        .init(kind: .codex, isInstalled: false, capability: "Capability text from the engine.", limitation: "Limitation text from the engine."),
        .init(kind: .grok, isInstalled: false, capability: "Capability text from the engine.", limitation: "Limitation text from the engine."),
        .init(kind: .kiro, isInstalled: false, capability: "", limitation: "", isAvailable: false),
    ]
    func installIntegration(_ kind: AgentKind) throws {}
    func removeIntegration(_ kind: AgentKind) throws {}
    var testCommands: [String: String] = [:]
    var projectFolders = ["/p/Orchard"]
    var prompts = SavedPrompt.defaults
    var newSession = NewSessionSettings()
    var limits = [AgentLimit(kind: .codex, window: "5 hours", remaining: 0.62, resetsAt: Date() + 7200, readAt: Date())]
    var limitsEnabled = true
    var keepAwakeWhileWorking = false
    var proposals: [ProfileProposal] = []
    func accept(_ proposal: ProfileProposal) { proposals.removeAll { $0 == proposal } }
    func reject(_ proposal: ProfileProposal) { proposals.removeAll { $0 == proposal } }
    func menuCommands(for bundleID: String?) async -> [MenuCommand] { [MenuCommand(path: ["File", "New Tab"], shortcut: KeyStroke("⌘T", keyCode: 17, command: true)), MenuCommand(path: ["View", "Show Reader"]), MenuCommand(path: ["File", "Export as PDF…"])] }
    func deckWasShown(_ deck: DeckState) {}
    var problem: String?
    var agentLayerEnabled = true
    var restartsWhenIdle = true
    func start() {}
    func emergencyDisable() { isPaused = true }
}

/// Renders the real views to PNG so the design can be checked without screen recording permission.
@MainActor
enum Snapshots {
    static func write(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let e = MockEngine()
        let sys = e.profiles[0], safari = e.profiles.first { $0.id == "safari" }!, agents = e.profiles.first { $0.id == "agents" }!, code = e.profiles.first { $0.id == "vscode" }!
        func state(_ phase: FieldState.Phase, _ x: Double = 0, _ y: Double = 0, value: Double? = nil, steps: Int = 0, area: Area = .centre, touch: CGPoint? = nil) -> FieldState {
            var s = FieldState(); s.phase = phase; s.offset = .init(x: x, y: y); s.value = value; s.stepCount = steps; s.area = area; s.touch = touch; return s
        }
        var picked = state(.fired(nil, label: "Next needing you")); picked.title = "Lighthouse"; picked.detail = "Needs permission"
        let hud = VStack(spacing: 0) {
            HStack(spacing: 0) {
                cell(sys, state(.ready)); cell(sys, state(.adjusting, 0.5, 0.2, value: 0.62, area: .right, touch: .init(x: 0.94, y: 0.6))); cell(code, state(.ready))
            }
            HStack(spacing: 0) {
                cell(safari, state(.fired(.right, label: "Next tab"), 0.3, 0.5, steps: 3, area: .top, touch: .init(x: 0.7, y: 0.95))); cell(safari, state(.armed(.left), -1, 0, touch: .init(x: 0.3, y: 0.5))); cell(agents, state(.ready))
            }
            HStack(spacing: 0) { cell(agents, picked); cell(sys, state(.blocked(reason: "Safari has nothing to go forward to, so Forward is switched off right now."))); cell(sys.mirrored, state(.ready)) }
            HStack(spacing: 30) { Mark().frame(width: 256, height: 175); Mark().frame(width: 64, height: 44); Mark().frame(width: 24, height: 17); Image(nsImage: MenuBarIcon.image(paused: false, alert: false)); Image(nsImage: MenuBarIcon.image(paused: true, alert: false)); Image(nsImage: MenuBarIcon.image(paused: false, alert: true)) }.padding(20)
        }.background(Color(hex: 0xDCD2EA))
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? enc.encode(ProfileDocument(profiles: BuiltInProfiles.all, ring: BuiltInProfiles.ring)).write(to: dir.appendingPathComponent("profiles.json"))
        var deck = state(.fired(.up, label: "Next prompt"), 0, 0.5, steps: 2, area: .left, touch: .init(x: 0.05, y: 0.6))
        deck.title = "Run the tests"; deck.detail = "Atlas"
        deck.deck = DeckState(index: 1, count: 6, title: "Run the tests", text: "Run the tests and fix what fails. Start with the parser, and stop if you need to change the public API.", targetName: "Atlas", targetKind: .codex)
        var asked = deck; asked.deck = DeckState(index: 0, count: 6, title: "Keep going", text: "Keep going.", targetName: "Lighthouse", targetKind: .claudeCode, blockedReason: "Lighthouse is waiting for an answer, and this could be taken as one."); asked.title = "Keep going"; asked.detail = "Lighthouse"
        var file = state(.fired(.right, label: "Next file"), 0.4, 0, steps: 3, area: .bottom, touch: .init(x: 0.6, y: 0.05))
        file.title = "TideTable.swift"; file.detail = "+48 −12"
        file.files = FileScrub(index: 2, count: 7, path: "Sources/Lighthouse/TideTable.swift", added: 48, removed: 12, isUntracked: false, totalAdded: 131, totalRemoved: 40)
        func pair(_ s: FieldState, _ id: String) -> some View {
            VStack(spacing: 10) { AgentCard(sessions: e.sessions, selectedID: id, field: s, limits: e.limits); FieldView(profile: agents, state: s) }.padding(24).frame(height: 560, alignment: .bottom)
        }
        render(HStack(spacing: 0) { pair(state(.ready), "1"); pair(deck, "2"); pair(asked, "1"); pair(file, "1") }.background(Color(hex: 0xDCD2EA)), dir.appendingPathComponent("agents-hud.png"), dark: false)
        for tab in AgentsTab.allCases {
            let nav = Navigation(); nav.pane = .agents; nav.agentsTab = tab
            window(MainWindow(engine: e, nav: nav), .init(width: 1040, height: 740), dir.appendingPathComponent("agents-\(tab).png"), dark: tab == .prompts)
        }
        var suggested = safari; suggested.name = "Safari"
        window(ProposalReview(proposal: ProfileProposal(id: "p", date: Date(), profiles: [suggested]), finish: { _ in }), .init(width: 440, height: 600), dir.appendingPathComponent("proposal.png"), dark: false)
        window(MenuCommandPicker(appName: "Safari", load: { await e.menuCommands(for: nil) }, finish: { _ in }), .init(width: 460, height: 470), dir.appendingPathComponent("menus.png"), dark: false)
        render(hud, dir.appendingPathComponent("hud.png"), dark: false)
        func ring(_ phase: FieldState.Phase, _ pick: Int?) -> some View {
            var s = state(phase)
            var slots = BuiltInProfiles.ring.slots
            if pick == 4 { slots[4] = Control("Run tests", symbol: "checkmark.diamond", .shell(name: "test", command: "npm test", directory: nil), commit: .confirm) }
            s.ring = RingState(slots: slots, picked: pick)
            return RingView(state: s).padding(30).background(Color(hex: 0xDCD2EA))
        }
        render(ring(.ready, nil), dir.appendingPathComponent("ring-rest.png"), dark: false)
        render(ring(.picked(needsClick: false), 1), dir.appendingPathComponent("ring-picked.png"), dark: false)
        render(ring(.picked(needsClick: true), 4), dir.appendingPathComponent("ring-click.png"), dark: false)
        let writing = e.profiles.first { $0.id == "writing" }!
        render(cell(writing, state(.ready)).background(Color(hex: 0xDCD2EA)), dir.appendingPathComponent("writing-guide.png"), dark: false)
        for (id, name) in [(Ring.listID, "ring-editor"), ("writing", "writing-editor")] {
            let nav = Navigation(); nav.profileID = id
            window(MainWindow(engine: e, nav: nav), .init(width: 1040, height: 740), dir.appendingPathComponent("\(name).png"), dark: false)
        }
        var shared = safari
        shared.id = "shared"; shared.name = "Writer’s keys"
        shared.click = Control("Sign off", symbol: "text.quote", .text("Thanks,\nSam"))
        var sharedRing = BuiltInProfiles.ring
        sharedRing[4] = Control("Run tests", symbol: "checkmark.diamond", .shell(name: "test", command: "npm test", directory: "~/Projects/app"))
        window(ProposalReview(proposal: ProfileProposal(id: "f", date: Date(), profiles: [shared], ring: sharedRing, file: "Writer’s keys.swaypad"), finish: { _ in }), .init(width: 440, height: 660), dir.appendingPathComponent("open-file.png"), dark: false)
        for (pane, dark) in [(Pane.controls, false), (.agents, false), (.why, true), (.settings, false), (.controls, true)] {
            let nav = Navigation(); nav.pane = pane; nav.profileID = "safari"
            window(MainWindow(engine: e, nav: nav), .init(width: 1040, height: 740), dir.appendingPathComponent("\(pane)\(dark ? "-dark" : "").png"), dark: dark)
        }
        for s in Tutorial.Step.allCases { window(Tutorial(engine: e, step: s) {}, .init(width: 580, height: 580), dir.appendingPathComponent("tutorial-\(s).png"), dark: false) }
    }
    /// The Dock icon: the mark on silk, at Apple's grid (824 of 1024).
    static func icon(to url: URL) {
        let tile = ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous).fill(Color(hex: 0x1A0428)).frame(width: 824, height: 824).shadow(color: .black.opacity(0.3), radius: 14, y: 10)
            silk.frame(width: 824, height: 824).clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous))
            Mark().frame(width: 560).shadow(color: Color(hex: 0x12021F).opacity(0.6), radius: 30, y: 18)
            RoundedRectangle(cornerRadius: 185, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 3).frame(width: 824, height: 824)
        }
        .frame(width: 1024, height: 1024)
        let r = ImageRenderer(content: tile); r.scale = 1
        if let t = r.nsImage?.tiffRepresentation, let b = NSBitmapImageRep(data: t) { try? b.representation(using: .png, properties: [:])?.write(to: url) }
    }
    /// Three folds of light, brightest along their crests.
    private static var silk: some View {
        Canvas { c, size in
            let w = size.width, h = size.height
            func fold(_ y: CGFloat, _ depth: CGFloat, _ colours: [Color], _ opacity: Double) {
                var p = Path()
                p.move(to: .init(x: -w * 0.1, y: h * y))
                p.addCurve(to: .init(x: w * 1.1, y: h * (y + 0.10)), control1: .init(x: w * 0.3, y: h * (y - 0.16)), control2: .init(x: w * 0.6, y: h * (y + 0.24)))
                p.addLine(to: .init(x: w * 1.1, y: h * (y + depth + 0.10))); p.addLine(to: .init(x: -w * 0.1, y: h * (y + depth))); p.closeSubpath()
                var layer = c
                layer.addFilter(.blur(radius: 34)); layer.opacity = opacity
                layer.fill(p, with: .linearGradient(Gradient(colors: colours), startPoint: .init(x: 0, y: h * y), endPoint: .init(x: w, y: h * (y + depth))))
            }
            fold(0.06, 0.16, [Color(hex: 0x4B0B6B), Color(hex: 0x7A5AE0), lamp], 0.75)
            fold(0.46, 0.20, [coral, orchid, Color(hex: 0x6B2AC0)], 0.62)
            fold(0.86, 0.30, [Color(hex: 0xE8688A), Color(hex: 0x8F4FD0), lamp], 0.8)
        }
    }
    private static func cell(_ p: Profile, _ s: FieldState) -> some View { FieldView(profile: p, state: s, appName: p.name).padding(30) }
    private static func render(_ v: some View, _ url: URL, dark: Bool) {
        let r = ImageRenderer(content: v.environment(\.colorScheme, dark ? .dark : .light)); r.scale = 2
        if let img = r.nsImage, let t = img.tiffRepresentation, let b = NSBitmapImageRep(data: t) { try? b.representation(using: .png, properties: [:])?.write(to: url) }
    }
    private static func window(_ v: some View, _ size: NSSize, _ url: URL, dark: Bool) {
        let w = NSWindow(contentRect: .init(origin: .init(x: -5000, y: -5000), size: size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: v); w.contentView = host
        w.setContentSize(size); w.orderFrontRegardless()
        RunLoop.main.run(until: .now + 0.8)
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) { host.cacheDisplay(in: host.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: url) }
        w.orderOut(nil)
    }
}
