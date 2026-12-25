import AppKit
import Observation

/// The command line tools agents are asked through. nil means don't ask.
public struct AgentTools: Sendable {
    public var claude: URL?
    public var t3: URL?
    public init(claude: URL? = nil, t3: URL? = nil) { self.claude = claude; self.t3 = t3 }
    public static var installed: AgentTools { AgentTools(claude: ToolLocator.find("claude"), t3: ToolLocator.find("t3")) }
}

@MainActor @Observable
public final class LiveEngine: SwaypadEngine {
    public private(set) var isHeld = false
    public private(set) var field = FieldState()
    public private(set) var frontAppName = ""
    public private(set) var frontBundleID: String?
    public private(set) var anchor = CGPoint.zero
    public private(set) var hasAccessibility = false
    public private(set) var profiles: [Profile] = []
    public private(set) var records: [GestureRecord] = []
    public private(set) var sessions: [AgentSession] = []
    public private(set) var systemConflicts: [Conflict] = []
    public private(set) var agentIntegrations: [AgentIntegration] = []
    public var selectedSessionID: String?
    public var problem: String?
    /// The profile of the current or just finished hold, so the guide does not change under the finger.
    private var heldProfile: Profile?

    public var isPaused: Bool { didSet { if isPaused != oldValue { defaults.set(isPaused, forKey: "paused"); pausedChanged() } } }
    public var activationKey: ActivationKey { didSet { defaults.set(activationKey.rawValue, forKey: "activationKey"); restartInput() } }
    public var globalSensitivity: Double { didSet { defaults.set(globalSensitivity, forKey: "sensitivity") } }
    public var leftHanded: Bool { didSet { defaults.set(leftHanded, forKey: "leftHanded"); heldProfile = nil } }
    public var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: "haptics") } }
    public var agentLayerEnabled: Bool { didSet { defaults.set(agentLayerEnabled, forKey: "agentLayer") } }
    public var testCommands: [String: String] { didSet { defaults.set(testCommands, forKey: "testCommands") } }
    /// Folders T3 Code is asked about, besides those of sessions already seen.
    public var projectFolders: [String] { didSet { defaults.set(projectFolders, forKey: "projectFolders") } }
    /// Set by the interface to show a permission request. Without it the request opens as a text file.
    @ObservationIgnored public var onReviewPermission: ((AgentSession) -> Void)?
    /// Set while a window is open: permission and conflicts are then kept up to date on screen.
    @ObservationIgnored public var isInterfaceVisible = false {
        didSet {
            guard isInterfaceVisible != oldValue else { return }
            refresher?.cancel(); refresher = nil // so that opening a window refreshes at once
            if isInterfaceVisible { refreshConflicts() }
            schedulePolling()
        }
    }

    public var activeProfile: Profile {
        if let heldProfile { return heldProfile }
        _ = profiles // the store itself is not observed
        let p = store.profile(for: frontBundleID)
        return leftHanded ? p.mirrored : p
    }

    @ObservationIgnored private let input: InputSource?
    @ObservationIgnored private let paths: EnginePaths
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let volume: VolumeControlling
    @ObservationIgnored private let actions: ActionPerforming
    @ObservationIgnored private let system: SystemMonitoring
    @ObservationIgnored private let agents: AgentService
    @ObservationIgnored private let t3Path: URL?
    @ObservationIgnored private let emergency: EmergencyHotKey?
    @ObservationIgnored private let maxHold: Duration
    @ObservationIgnored private var store: ProfileStore
    @ObservationIgnored private var recognizer: GestureRecognizer?
    @ObservationIgnored private var target = FrontApp(name: "the front app", bundleID: nil, pid: -1)
    @ObservationIgnored private var holdNumber = 0
    @ObservationIgnored private var block: String?
    @ObservationIgnored private var picked: (title: String, detail: String)?
    @ObservationIgnored private var holdLimit: Task<Void, Never>?
    @ObservationIgnored private var refresher: Task<Void, Never>?
    @ObservationIgnored private var queue: Task<Void, Never>?
    /// Actions waiting for the keyboard to get back to the target app, in order.
    @ObservationIgnored private var deferredQueue: Task<Void, Never>?
    @ObservationIgnored private var deferred = 0
    /// Holds that were cancelled, so whatever they queued must not run.
    @ObservationIgnored private var droppedHolds = Set<Int>()
    /// Shown under the action while it has to wait for the key to be let go.
    @ObservationIgnored private var waitNote: String?
    @ObservationIgnored private var running: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var lastRepeat: (hold: Int, label: String, count: Int)?
    @ObservationIgnored private var inputProblem: String?
    @ObservationIgnored private var emergencyRefused = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var snapshot: SystemSnapshot?

    /// Everything outside the engine can be replaced. With `input` nil nothing listens for the key,
    /// but volume, profiles and agents still work.
    public init(input: InputSource? = nil, paths: EnginePaths = .live, defaults: UserDefaults = .standard,
                volume: VolumeControlling? = nil, actions: ActionPerforming? = nil, system: SystemMonitoring? = nil,
                runner: CommandRunning = ProcessRunner(), tools: AgentTools = .installed,
                emergencyKey: Bool = true, maxHold: Duration = .seconds(20)) {
        self.input = input; self.paths = paths; self.defaults = defaults; self.maxHold = maxHold
        self.volume = volume ?? SystemVolume()
        self.actions = actions ?? SystemActions(paths: paths, runner: runner)
        self.system = system ?? SystemMonitor()
        emergency = emergencyKey ? EmergencyHotKey() : nil
        t3Path = tools.t3
        agents = AgentService(paths: paths, runner: runner, claude: tools.claude, t3: tools.t3)
        store = ProfileStore(url: paths.profiles)
        isPaused = defaults.bool(forKey: "paused")
        activationKey = defaults.string(forKey: "activationKey").flatMap(ActivationKey.init) ?? .rightOption
        let sensitivity = defaults.double(forKey: "sensitivity")
        globalSensitivity = sensitivity > 0 ? min(4, max(0.25, sensitivity)) : 1
        leftHanded = defaults.bool(forKey: "leftHanded")
        hapticsEnabled = defaults.object(forKey: "haptics") as? Bool ?? true
        agentLayerEnabled = defaults.object(forKey: "agentLayer") as? Bool ?? true
        testCommands = defaults.dictionary(forKey: "testCommands") as? [String: String] ?? [:]
        projectFolders = defaults.stringArray(forKey: "projectFolders") ?? []
        profiles = store.profiles
        sessions = agents.sessions
        refreshIntegrations()
    }

    // MARK: Life cycle

    public func start() {
        guard !started else { return }
        started = true
        input?.onEvent = { [weak self] in self?.handle($0) }
        system.onFrontAppChange = { [weak self] in self?.frontAppChanged() }
        system.onInterrupt = { [weak self] in self?.cancelHold($0) }
        volume.onChange = { [weak self] _ in self?.compose() }
        agents.onChange = { [weak self] in self?.agentsChanged() }
        emergencyRefused = emergency?.register { [weak self] in self?.emergencyDisable() } == false
        hasAccessibility = system.isTrusted
        frontAppChanged()
        restartInput()
        agents.watch()
        agents.readInbox()
        schedulePolling()
    }

    /// Whether anything can change without telling anyone and be noticed: a window showing it, a
    /// capture layer that failed, or an agent that has to be asked. Otherwise nothing wakes up.
    var needsPolling: Bool {
        isInterfaceVisible || inputProblem != nil
            || (!isPaused && (defaults.bool(forKey: "t3Enabled") || agents.installer.isInstalled(.claudeCode)))
    }
    var isPolling: Bool { refresher != nil }

    private func schedulePolling() {
        guard started else { return }
        if !needsPolling { refresher?.cancel(); refresher = nil; return }
        guard refresher == nil else { return }
        refresher = Task { [weak self] in
            while !Task.isCancelled {
                guard await self?.refresh() != nil else { return }
                // Loose enough for macOS to run it with other timers.
                try? await Task.sleep(for: .seconds(8), tolerance: .seconds(4))
            }
        }
    }

    /// Permission, conflicts and agent lists, which all change without telling anyone.
    public func refresh() async {
        let trusted = system.isTrusted
        if trusted != hasAccessibility {
            hasAccessibility = trusted
            if inputProblem != nil { restartInput() }
        }
        refreshConflicts()
        guard !isPaused else { return }
        let claude = agents.installer.isInstalled(.claudeCode), t3 = defaults.bool(forKey: "t3Enabled")
        guard claude || t3 else { return agents.readInbox() }
        let folders = Set(projectFolders + testCommands.keys + sessions.map(\.directory))
        await agents.poll(claudeEnabled: claude, t3Enabled: t3, projects: folders.sorted())
    }

    public func emergencyDisable() {
        cancelHold(.emergency)
        droppedHolds.insert(holdNumber) // also anything released but not yet typed
        isPaused = true
        input?.stop()
    }

    private func pausedChanged() {
        if isPaused { cancelHold(.paused) }
        restartInput()
    }

    private func restartInput() {
        guard started, let input else { return refreshConflicts() }
        cancelHold(.paused)
        input.stop()
        inputProblem = nil
        if !isPaused {
            do { try input.start(activationKey) } catch { inputProblem = error.localizedDescription }
        }
        refreshConflicts()
        schedulePolling()
    }

    public func requestAccessibility() {
        system.requestTrust()
        hasAccessibility = system.isTrusted
    }

    private func refreshConflicts() {
        let now = system.snapshot()
        snapshot = now
        var found = ConflictDetector.system(now, key: activationKey)
        if input == nil {
            found.append(Conflict(id: "capture", severity: .warning, title: "Trackpad capture isn’t connected yet",
                                  detail: "This build can’t listen for the key. Profiles, volume and agent sessions still work."))
        }
        if let inputProblem { found.append(Conflict(id: "input", severity: .blocking, title: "Swaypad can’t listen for the key", detail: inputProblem)) }
        if emergencyRefused { found.append(Conflict(id: "emergency-refused", severity: .warning, title: "⌃⌥⌘Esc couldn’t be set up", detail: "Another app may own it. Pause from the menu bar instead.")) }
        if let notice = store.notice { found.append(Conflict(id: "profiles", severity: .warning, title: "Your profiles were reset", detail: notice)) }
        if found != systemConflicts { systemConflicts = found }
    }

    // MARK: Gestures

    private func handle(_ event: InputEvent) {
        if case .began(let shift) = event { return begin(shift: shift) }
        guard isHeld, var r = recognizer else { return }
        if case .shift(let on) = event { return layer(shift: on) }
        if case .cancelled(let reason) = event {
            droppedHolds.insert(holdNumber)
            if deferred > 0 { record("Queued shortcuts", .cancelled, reason.explanation) }
        }
        if case .ended = event { waitNote = nil }
        r.volume = volume.reading.value
        r.volumeProblem = volume.reading.problem
        let effects = r.handle(event)
        recognizer = r
        switch r.state.phase {
        case .ready, .tracking: block = nil; picked = nil
        default: break
        }
        effects.forEach(apply)
        compose()
        if r.isFinished { finish() }
    }

    private func begin(shift: Bool) {
        guard !isPaused, !isHeld else { return }
        holdNumber += 1
        deferred = 0; waitNote = nil
        // A capture layer that had to take focus says which app it took it from.
        target = input?.focusOwner ?? system.frontApp ?? FrontApp(name: "the front app", bundleID: nil, pid: -1)
        frontAppName = target.name; frontBundleID = target.bundleID
        hasAccessibility = system.isTrusted
        volume.refresh()
        block = nil; picked = nil
        use(shift && agentLayerEnabled ? store.agentLayer : store.profile(for: target.bundleID))
        anchor = system.pointer
        isHeld = true
        compose()
        holdLimit = Task { [weak self, maxHold] in
            try? await Task.sleep(for: maxHold)
            if !Task.isCancelled { self?.cancelHold(.timeout) }
        }
    }

    private func use(_ profile: Profile) {
        let r = GestureRecognizer(profile: profile.guardingTests, sensitivity: globalSensitivity, leftHanded: leftHanded)
        recognizer = r
        heldProfile = r.profile
    }

    /// Shift pressed or let go before any movement switches between the agent layer and the app.
    private func layer(shift: Bool) {
        guard agentLayerEnabled, let r = recognizer, r.state.phase == .ready, r.state.offset == .zero else { return }
        let landed = r.state.touch
        use(shift ? store.agentLayer : store.profile(for: target.bundleID))
        if landed != nil { _ = recognizer?.handle(.landed(landed)) }
        compose()
    }

    private func cancelHold(_ reason: CancelReason) {
        guard isHeld else { return }
        input?.cancelHold(reason)
        handle(.cancelled(reason))
    }

    private func finish() {
        holdLimit?.cancel()
        isHeld = false
        recognizer = nil
        let number = holdNumber
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            if let self, !self.isHeld, self.holdNumber == number { self.heldProfile = nil }
        }
    }

    private func frontAppChanged() {
        let app = system.frontApp
        // Reading the trackpad makes Swaypad itself the front app for a moment. That is not a change of app.
        // macOS can also report no front app at all then.
        if input?.focusOwner != nil, app == nil || app?.pid == ProcessInfo.processInfo.processIdentifier { return }
        if isHeld, app?.pid != target.pid { cancelHold(.appChanged) }
        frontAppName = app?.name ?? ""
        frontBundleID = app?.bundleID
        if !isHeld { heldProfile = nil }
    }

    /// The recognizer's state plus what only the Mac knows: real volume, mute, refusals and picks.
    private func compose() {
        guard let r = recognizer else {
            // The last write can land just after release, while the guide is still showing the number.
            if field.phase == .adjusting, field.value != nil { field.value = volume.reading.value }
            return
        }
        var f = r.state
        let reading = volume.reading
        f.isMuted = reading.isMuted
        if f.value != nil { f.value = reading.value ?? f.value }
        if let block { f.phase = .blocked(reason: block) }
        f.title = picked?.title
        let steps = abs(f.stepCount)
        f.detail = picked?.detail ?? waitNote.map { steps > 1 ? "\(steps) times when you let go" : $0 }
        if f != field { field = f }
    }

    private func apply(_ effect: GestureEffect) {
        switch effect {
        case .setVolume(let v): volume.set(v)
        case .stepBrightness(let direction):
            let result = actions.stepBrightness(direction)
            if !result.succeeded && block == nil { block = result.message; record("Brightness", .blocked, result.message) }
        case .tick: if hapticsEnabled { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        case .armed(let control): preflight(control)
        case .perform(let control): perform(control)
        case .adjusted(.volume):
            volume.refresh()
            let level = volume.reading.value.map { "Volume set to \(Int(($0 * 100).rounded()))%." } ?? "Changed the volume."
            record("Volume", .fired, level)
        case .adjusted(.brightness):
            let n = recognizer?.state.stepCount ?? 0
            if block == nil && n != 0 { record("Brightness", .fired, "Pressed brightness \(n > 0 ? "up" : "down") \(abs(n)) time\(abs(n) == 1 ? "" : "s").") }
        case .dropped(let label, let reason): record(label, .cancelled, reason)
        case .cancelled(let reason, let label): record(label ?? "Gesture", .cancelled, reason.explanation)
        case .blocked(let label, let reason): record(label, .blocked, reason)
        }
    }

    /// Says why an armed action will not work while the finger is still there to move back.
    private func preflight(_ control: Control) {
        picked = nil
        let number = holdNumber, app = target
        // A menu read while the app is not active can call anything switched off. It is read again
        // before the shortcut is pressed.
        if input?.focusOwner != nil && hasAccessibility { return }
        track { [weak self] in
            guard let self, let reason = await self.actions.check(control, in: app), self.holdNumber == number else { return }
            switch self.recognizer?.state.phase {
            case .armed, .needsConfirm: self.block = reason; self.compose()
            default: break
            }
        }
    }

    private func perform(_ control: Control) {
        let number = holdNumber, app = target, profileName = heldProfile?.name ?? ""
        let waits = input?.focusOwner != nil && control.action.waitsForFocus
        if waits {
            deferred += 1
            if control.commit != .release { waitNote = "Runs when you let go" }
        }
        let previous = !control.action.isQuick ? nil : waits ? deferredQueue : queue
        let task = track { [weak self] in
            await previous?.value
            guard let self else { return }
            var result: ActionResult
            if waits {
                let returned = await self.input?.focusReturned() ?? false
                guard !self.droppedHolds.contains(number) else { return }
                if returned {
                    // A little room between presses, so an app keeps up with several steps.
                    try? await Task.sleep(for: .milliseconds(25))
                    result = await self.execute(control.action, control, in: app)
                } else {
                    result = .failed("Swaypad couldn’t give \(app.name) the keyboard back, so nothing was pressed. Click \(app.name) and try again.")
                }
            } else {
                result = await self.execute(control.action, control, in: app)
            }
            self.record(control.label, result.succeeded ? .fired : .blocked, result.message, profile: profileName, app: app.name, hold: number)
            guard self.holdNumber == number else { return }
            // Shown even after release, while the guide is still on screen.
            if !result.succeeded {
                self.block = result.message
                self.field.phase = .blocked(reason: result.message)
            } else if let picked = self.picked {
                self.field.title = picked.title
                self.field.detail = picked.detail
            }
        }
        // Key presses keep their order. Slow things run beside them.
        if control.action.isQuick { if waits { deferredQueue = task } else { queue = task } }
    }

    @discardableResult
    private func track(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let id = UUID()
        let task = Task { [weak self] in await work(); self?.running[id] = nil }
        running[id] = task
        return task
    }

    /// Waits for actions already started.
    public func waitUntilIdle() async {
        while let task = running.values.first { await task.value }
    }

    private func execute(_ action: Action, _ control: Control, in app: FrontApp) async -> ActionResult {
        switch action {
        case .agent(let a): return await agent(a, app: app)
        case .sequence(let steps):
            guard !steps.isEmpty else { return .failed("This sequence has no steps. Add some in Controls.") }
            for (i, step) in steps.enumerated() {
                let result = await execute(step, control, in: app)
                if !result.succeeded { return .failed("Step \(i + 1) failed. \(result.message) The steps after it did not run.") }
            }
            return .ok("Ran \(steps.count) steps.")
        default:
            var step = control
            step.action = action
            return await actions.perform(step, in: app)
        }
    }

    // MARK: Agents

    private var selected: AgentSession? { sessions.first { $0.id == selectedSessionID } ?? sessions.first }

    private func agent(_ action: AgentAction, app: FrontApp) async -> ActionResult {
        let none = "No agent sessions yet. Turn on an integration under Coding agents."
        switch action {
        case .nextNeedingAttention:
            let waiting = sessions.filter(\.status.needsAttention)
            guard !waiting.isEmpty else { return .failed("No session is waiting for you.") }
            let i = waiting.firstIndex { $0.id == selectedSessionID }.map { ($0 + 1) % waiting.count } ?? 0
            return pick(waiting[i])
        case .previousSession, .nextSession:
            guard !sessions.isEmpty else { return .failed(none) }
            let step = action == .nextSession ? 1 : -1
            let i = sessions.firstIndex { $0.id == selected?.id } ?? 0
            return pick(sessions[(i + step + sessions.count) % sessions.count])
        case .openSession:
            guard let s = selected else { return .failed(none) }
            return await agents.open(s)
        case .openDiff:
            guard let s = selected else { return .failed(none) }
            return await agents.openDiff(s)
        case .runSavedTest:
            guard let s = selected else { return .failed(none) }
            guard let command = testCommands[s.directory], !command.isEmpty else {
                return .failed("No test command is saved for \(s.project). Add one under Coding agents.")
            }
            return await actions.perform(Control("Run saved test", symbol: "checkmark.diamond.fill", .shell(name: "\(s.project) test", command: command, directory: s.directory)), in: app)
        case .reviewPermission:
            guard let s = sessions.first(where: { $0.id == selectedSessionID && $0.status == .needsPermission }) ?? sessions.first(where: { $0.status == .needsPermission }) else {
                return .failed("No session is asking for permission.")
            }
            return review(s)
        }
    }

    private func pick(_ s: AgentSession) -> ActionResult {
        selectedSessionID = s.id
        picked = (s.project, s.status.words)
        compose()
        return .ok("Selected a session.")
    }

    private func review(_ s: AgentSession) -> ActionResult {
        selectedSessionID = s.id
        guard let detail = s.permissionDetail else {
            return .failed("The whole request wasn’t reported, so Swaypad won’t show part of it. Read it in the session.")
        }
        if let onReviewPermission { onReviewPermission(s); return .ok("Showing the full request.") }
        let file = paths.temporary.appendingPathComponent("request-\(UUID().uuidString).txt")
        guard PrivateFile.write(Data(detail.utf8), to: file), NSWorkspace.shared.open(file) else { return .failed("The request could not be opened. Read it in the session.") }
        return .ok("Opened the full request. Answer it in the session.")
    }

    public func open(_ session: AgentSession) {
        track { [weak self] in
            guard let self else { return }
            let result = await self.agents.open(session)
            if !result.succeeded { self.problem = result.message }
            self.record("Open session", result.succeeded ? .fired : .blocked, result.message, profile: "Coding agents")
        }
    }

    public func openDiff(_ session: AgentSession) {
        track { [weak self] in
            guard let self else { return }
            let result = await self.agents.openDiff(session)
            if !result.succeeded { self.problem = result.message }
            self.record("Open changes", result.succeeded ? .fired : .blocked, result.message, profile: "Coding agents")
        }
    }

    private func agentsChanged() {
        if agents.sessions != sessions { sessions = agents.sessions }
        refreshIntegrations()
    }

    private func refreshIntegrations() {
        func silent(_ kind: AgentKind, _ installed: Bool) -> String { installed && !agents.heardFrom.contains(kind) ? "Turned on, but no events have arrived yet. " : "" }
        let claude = agents.installer.isInstalled(.claudeCode), codex = agents.installer.isInstalled(.codex)
        let next = [
            AgentIntegration(kind: .claudeCode, isInstalled: claude,
                             capability: "Reports working, waiting, finished and failed turns, and the full permission request. “Open changes” comes from git, not from the agent.",
                             limitation: silent(.claudeCode, claude) + "Can’t focus a session’s existing window, and never approves anything."),
            AgentIntegration(kind: .codex, isInstalled: codex,
                             capability: "Reports working and finished turns and permission requests. “Open changes” comes from git, not from the agent.",
                             limitation: silent(.codex, codex) + "Run /hooks in Codex and trust the Swaypad entries, or nothing arrives. Questions and failed turns aren’t reported."),
            AgentIntegration(kind: .t3, isInstalled: defaults.bool(forKey: "t3Enabled"),
                             capability: "Reads thread status with the t3 command and opens threads by their link. “Open changes” comes from git, not from T3 Code.",
                             limitation: "Only for project folders Swaypad already knows. T3 Code doesn’t give out permission request text."),
        ]
        if next != agentIntegrations { agentIntegrations = next }
    }

    public func installIntegration(_ kind: AgentKind) throws {
        if kind == .t3 {
            guard t3Path != nil else { throw ProfileError("The t3 command wasn’t found. Install it from T3 Code, then try again.") }
            defaults.set(true, forKey: "t3Enabled")
        } else {
            try agents.installer.install(kind)
        }
        refreshIntegrations()
        schedulePolling()
        if started { track { [weak self] in await self?.refresh() } }
    }

    public func removeIntegration(_ kind: AgentKind) throws {
        if kind == .t3 { defaults.set(false, forKey: "t3Enabled") } else { try agents.installer.remove(kind) }
        agents.forget(kind)
        agentsChanged()
        schedulePolling()
    }

    // MARK: Profiles

    public func save(_ profile: Profile) { store.save(profile); profilesChanged() }
    public func resetToBuiltIn(_ id: String) { store.reset(id); profilesChanged() }
    public func delete(_ id: String) { store.delete(id); profilesChanged() }
    public func exportProfiles(_ ids: [String]) throws -> Data { try store.export(ids) }
    public func importProfiles(_ data: Data) throws -> [Profile] { try store.validateImport(data) }
    public func conflicts(for profile: Profile) -> [Conflict] {
        var now = snapshot ?? system.snapshot()
        now.hasAccessibility = hasAccessibility || now.hasAccessibility
        return ConflictDetector.profile(profile, among: profiles, now)
    }

    private func profilesChanged() {
        profiles = store.profiles
        if !isHeld { heldProfile = nil }
    }

    // MARK: Records

    public func clearRecords() { records = []; lastRepeat = nil }

    /// Labels and plain sentences only: never typed text, titles, addresses or anything on screen.
    private func record(_ label: String, _ outcome: GestureRecord.Outcome, _ explanation: String,
                        profile: String? = nil, app: String? = nil, hold: Int? = nil) {
        var explanation = explanation
        if let hold, outcome == .fired, let last = lastRepeat, last.hold == hold, last.label == label, records.first?.label == label {
            // Stepping repeats one action; show it once with a count.
            lastRepeat = (hold, label, last.count + 1)
            explanation += " Ran \(last.count + 1) times."
            records.removeFirst()
        } else {
            lastRepeat = hold.map { ($0, label, 1) }
        }
        records.insert(GestureRecord(profileName: profile ?? heldProfile?.name ?? activeProfile.name, appName: app ?? frontAppName,
                                     label: label, outcome: outcome, explanation: explanation), at: 0)
        if records.count > 50 { records.removeLast(records.count - 50) }
    }
}

extension Profile {
    /// Running a saved command always takes a confirming click, whatever the profile says.
    var guardingTests: Profile {
        func guarded(_ c: Control?) -> Control? {
            guard var c, c.action.runsTests else { return c }
            c.commit = .confirm
            return c
        }
        func axis(_ a: FieldAxis?) -> FieldAxis? {
            guard case .pair(let n, let p)? = a else { return a }
            return .pair(negative: guarded(n), positive: guarded(p))
        }
        var p = self
        p.centre = Field(vertical: axis(centre.vertical), horizontal: axis(centre.horizontal))
        for area in Area.allCases where area != .centre { p.edges[area] = axis(edges[area]) }
        // A click on its own has nothing to confirm it with.
        if p.click?.action.runsTests == true { p.click = nil }
        return p
    }
}

extension Action {
    var runsTests: Bool {
        switch self {
        case .agent(.runSavedTest): true
        case .sequence(let steps): steps.contains { $0.runsTests }
        default: false
        }
    }
    /// Done in a moment, so these are run one after another.
    var isQuick: Bool {
        switch self {
        case .keystroke, .media, .window, .agent(.previousSession), .agent(.nextSession), .agent(.nextNeedingAttention): true
        default: false
        }
    }
}

extension AgentStatus {
    var words: String {
        switch self {
        case .working: "Working"
        case .needsPermission: "Needs permission"
        case .needsInput: "Waiting for you"
        case .finished: "Finished"
        case .failed: "Failed"
        case .unknown: "Status not reported"
        }
    }
}
