import AppKit
import Observation

/// The command line tools agents are asked through. nil means don't ask.
public struct AgentTools: Sendable {
    public var claude: URL?
    public var t3: URL?
    /// Where the other agents' commands are. nil looks in the usual places.
    public var locate: (@Sendable (String) -> URL?)?
    /// The agents found on this Mac.
    public var available: Set<AgentKind>
    public init(claude: URL? = nil, t3: URL? = nil, available: Set<AgentKind> = [], locate: (@Sendable (String) -> URL?)? = { _ in nil }) {
        self.claude = claude; self.t3 = t3; self.available = available; self.locate = locate
    }
    public static var installed: AgentTools {
        AgentTools(claude: ToolLocator.find("claude"), t3: ToolLocator.find("t3"), available: AgentDetector.installed(), locate: nil)
    }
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
    public private(set) var ring = Ring()
    public private(set) var records: [GestureRecord] = []
    public private(set) var sessions: [AgentSession] = []
    public private(set) var systemConflicts: [Conflict] = []
    public private(set) var agentIntegrations: [AgentIntegration] = []
    /// Layout changes waiting for a yes or no.
    public private(set) var proposals: [ProfileProposal] = []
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
    /// Starts a fresh copy of Swaypad once a closed window has been left alone, to give memory back.
    public var restartsWhenIdle: Bool { didSet { defaults.set(restartsWhenIdle, forKey: "restartsWhenIdle") } }
    public var testCommands: [String: String] { didSet { defaults.set(testCommands, forKey: "testCommands") } }
    /// Folders T3 Code is asked about, besides those of sessions already seen.
    public var projectFolders: [String] { didSet { defaults.set(projectFolders, forKey: "projectFolders") } }
    /// The saved prompts, kept in their own private file.
    public var prompts: [SavedPrompt] {
        get { savedPrompts }
        set { savedPrompts = PromptStore.trimmed(newValue); promptStore.save(savedPrompts) }
    }
    private var savedPrompts: [SavedPrompt]
    /// What is left of each usage limit. Read only when the agent layer opens.
    public private(set) var limits: [AgentLimit] = []
    /// Off unless the user turns it on: reading runs the tool, which asks its maker's servers.
    public var limitsEnabled: Bool {
        didSet {
            defaults.set(limitsEnabled, forKey: "limitsEnabled")
            if !limitsEnabled { limits = []; limitsAsked = nil }
        }
    }
    /// Keeps the Mac awake while a session is reported working, for at most two hours after the
    /// last report.
    public var keepAwakeWhileWorking: Bool {
        didSet { defaults.set(keepAwakeWhileWorking, forKey: "keepAwake"); updateAwake() }
    }
    /// What a `.newSession` prompt starts.
    public var newSession: NewSessionSettings { didSet { defaults.set(try? JSONEncoder().encode(newSession), forKey: "newSession") } }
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
    @ObservationIgnored let agents: AgentService
    @ObservationIgnored private let t3Path: URL?
    @ObservationIgnored private let available: Set<AgentKind>
    @ObservationIgnored private let emergency: EmergencyHotKey?
    @ObservationIgnored private let maxHold: Duration
    @ObservationIgnored private var store: ProfileStore
    @ObservationIgnored private let promptStore: PromptStore
    /// The prompt chosen in this hold. Gone as soon as the finger lands anywhere else.
    @ObservationIgnored private var choice: Choice?
    @ObservationIgnored private var shownDeck: DeckState?
    /// Read when the hold began, and forgotten when it ends.
    @ObservationIgnored private var selection: String?
    @ObservationIgnored private var selectionRead = false
    @ObservationIgnored private var limitsAsked: Date?
    @ObservationIgnored var power: PowerHolding = PowerAssertion()
    /// The changed file being chosen, and what git said, asked once per folder in a hold.
    @ObservationIgnored private var scrub: Scrub?
    @ObservationIgnored private var changes: [String: ChangeList] = [:]
    @ObservationIgnored private var asking = Set<String>()
    @ObservationIgnored private var recognizer: GestureRecognizer?
    /// Held right now, so that leaving one layer lands on the right one.
    @ObservationIgnored private var shiftDown = false
    /// Files the user opened and hasn't answered. Held in memory only.
    @ObservationIgnored private var opened: [ProfileProposal] = []
    @ObservationIgnored private var target = FrontApp(name: "the front app", bundleID: nil, pid: -1)
    @ObservationIgnored private var holdNumber = 0
    @ObservationIgnored private var lastHoldEnd = Date.distantPast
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
        available = tools.available
        agents = AgentService(paths: paths, runner: runner, claude: tools.claude, t3: tools.t3, locate: tools.locate ?? ToolLocator.find)
        limitsEnabled = defaults.bool(forKey: "limitsEnabled")
        keepAwakeWhileWorking = defaults.bool(forKey: "keepAwake")
        promptStore = PromptStore(url: paths.prompts)
        savedPrompts = promptStore.load()
        newSession = defaults.data(forKey: "newSession").flatMap { try? JSONDecoder().decode(NewSessionSettings.self, from: $0) } ?? NewSessionSettings()
        store = ProfileStore(url: paths.profiles)
        isPaused = defaults.bool(forKey: "paused")
        activationKey = defaults.string(forKey: "activationKey").flatMap(ActivationKey.init) ?? .rightOption
        let sensitivity = defaults.double(forKey: "sensitivity")
        globalSensitivity = sensitivity > 0 ? min(4, max(0.25, sensitivity)) : 1
        leftHanded = defaults.bool(forKey: "leftHanded")
        hapticsEnabled = defaults.object(forKey: "haptics") as? Bool ?? true
        agentLayerEnabled = defaults.object(forKey: "agentLayer") as? Bool ?? true
        restartsWhenIdle = defaults.object(forKey: "restartsWhenIdle") as? Bool ?? true
        testCommands = defaults.dictionary(forKey: "testCommands") as? [String: String] ?? [:]
        projectFolders = defaults.stringArray(forKey: "projectFolders") ?? []
        profiles = store.profiles
        ring = store.ring
        sessions = agents.sessions
        proposals = ProposalStore(paths: paths).load()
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
        agents.onInbox = { [weak self] in self?.loadProposals() }
        emergencyRefused = emergency?.register { [weak self] in self?.emergencyDisable() } == false
        hasAccessibility = system.isTrusted
        frontAppChanged()
        restartInput()
        agents.watch()
        agents.readInbox()
        schedulePolling()
        updateAwake()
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
        actions.stopTyping()
        isPaused = true
        input?.stop()
    }

    private func pausedChanged() {
        if isPaused { cancelHold(.paused); actions.stopTyping() }
        restartInput()
        updateAwake()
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
        if let notice = store.notice { found.append(Conflict(id: "profiles", severity: .warning, title: store.lostOnlyRing ? "Your ring was reset" : "Your profiles were reset", detail: notice)) }
        if found != systemConflicts { systemConflicts = found }
    }

    private func refreshLimits() {
        guard limitsEnabled, limitsAsked.map({ -$0.timeIntervalSinceNow >= Limits.age }) ?? true else { return }
        limitsAsked = Date()
        track { [weak self] in
            guard let found = await self?.agents.readLimits(), let self, self.limitsEnabled else { return }
            // A tool that didn't answer this time keeps its older reading, with its age.
            let answered = Set(found.map(\.kind))
            self.limits = self.limits.filter { !answered.contains($0.kind) } + found
        }
    }

    private static let awakeAfterEvent: TimeInterval = 2 * 3600

    private func updateAwake() {
        guard started, keepAwakeWhileWorking, !isPaused, let reported = agents.lastReportOfWork,
              reported.addingTimeInterval(Self.awakeAfterEvent) > Date() else { return power.release() }
        power.hold(until: reported.addingTimeInterval(Self.awakeAfterEvent))
    }

    // MARK: Restarting

    /// Nothing is held, running or being asked, so quitting now would lose nothing.
    public var isIdle: Bool { !isHeld && opened.isEmpty && running.isEmpty && !agents.isPolling && ProcessRunner.live == 0 }
    public var secondsSinceHold: TimeInterval { isHeld ? 0 : -lastHoldEnd.timeIntervalSinceNow }

    /// Stops listening and watching, and returns what the next copy needs. This copy quits after it.
    public func handOver() -> Handover {
        input?.stop()
        emergency?.unregister()
        refresher?.cancel(); refresher = nil
        agents.stopWatching()
        power.release() // the next copy takes its own
        return Handover(records: records, selectedSessionID: selectedSessionID, heardFrom: Array(agents.heardFrom))
    }

    /// Takes up where the previous copy left off. Called before `start`.
    public func adopt(_ handover: Handover) {
        records = handover.records
        selectedSessionID = handover.selectedSessionID
        agents.heardFrom.formUnion(handover.heardFrom)
        refreshIntegrations()
    }

    // MARK: Gestures

    private func handle(_ event: InputEvent) {
        if case .began(let shift) = event { return begin(shift: shift) }
        guard isHeld, var r = recognizer else { return }
        if case .shift(let on) = event { shiftDown = on; return layer(shift: on) }
        if case .command(let on) = event { return command(on) }
        if case .cancelled(let reason) = event {
            droppedHolds.insert(holdNumber)
            if deferred > 0 { record("Queued shortcuts", .cancelled, reason.explanation) }
        }
        if case .ended = event { waitNote = nil }
        if case .click = event, let choice, choice.area == r.state.area, !r.isFinished, !r.isConfirming {
            return send(choice, &r)
        }
        if case .click = event, let scrub, scrub.area == r.state.area, !r.isFinished, !r.isConfirming {
            return open(scrub, &r)
        }
        r.volume = volume.reading.value
        r.volumeProblem = volume.reading.problem
        let pickBefore = r.state.ring?.picked
        let effects = r.handle(event)
        recognizer = r
        // A choice is only live while the finger last touched the edge it was made on.
        if let choice, choice.area != r.state.area { self.choice = nil }
        if let scrub, scrub.area != r.state.area { self.scrub = nil }
        switch r.state.phase {
        case .ready, .tracking: block = nil; picked = nil
        default: break
        }
        // What was wrong with one slot says nothing about the next.
        if r.state.ring?.picked != pickBefore, r.state.ring?.picked != nil { block = nil; picked = nil }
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
        block = nil; picked = nil; choice = nil; shownDeck = nil; selection = nil; selectionRead = false
        scrub = nil; changes = [:]; asking = []
        shiftDown = shift
        use(shift && agentLayerEnabled ? store.agentLayer : store.profile(for: target.bundleID))
        anchor = system.pointer
        sessions = agents.sessions // whoever needs you first, then held in that order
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
        if r.profile.mode == .agents { refreshLimits() }
        // The selection is read only when this layout could send it, and only as the hold begins.
        if !selectionRead, r.profile.hasPromptDeck, prompts.contains(where: { $0.text.contains(SavedPrompt.selectionMark) }) {
            selectionRead = true
            selection = system.selectedText(in: target)
        }
    }

    /// Shift pressed or let go before any movement switches between the agent layer and the app.
    private func layer(shift: Bool) {
        guard agentLayerEnabled, let r = recognizer, r.state.ring == nil, r.state.phase == .ready, r.state.offset == .zero else { return }
        let landed = r.state.touch
        use(shift ? store.agentLayer : store.profile(for: target.bundleID))
        if landed != nil { _ = recognizer?.handle(.landed(landed)) }
        compose()
    }

    /// Command pressed before any movement brings up the ring. Letting it go runs what is picked,
    /// and with nothing touched it goes back to the layout that was there.
    private func command(_ on: Bool) {
        guard var r = recognizer, on == (r.state.ring == nil) else { return }
        if !on, r.ringPick != nil {
            let effects = r.releaseRing()
            recognizer = r
            effects.forEach(apply)
            return compose()
        }
        guard r.isUnmoved else { return }
        let landed = r.state.touch
        block = nil; picked = nil; choice = nil; scrub = nil
        if on {
            let next = GestureRecognizer(ring: store.ring, sensitivity: globalSensitivity)
            recognizer = next
            heldProfile = next.profile
        } else {
            use(shiftDown && agentLayerEnabled ? store.agentLayer : store.profile(for: target.bundleID))
        }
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
        lastHoldEnd = Date()
        recognizer = nil
        choice = nil; shownDeck = nil; selection = nil; scrub = nil; changes = [:]
        if field.deck != nil { field.deck = nil }
        if field.files != nil { field.files = nil }
        if sessions != agents.sessions { sessions = agents.sessions }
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
        f.deck = choice.map(deck)
        f.files = scrub.flatMap { changes[$0.directory]?.scrub($0.offset) }
        f.title = f.deck?.title ?? f.files.map { ($0.path as NSString).lastPathComponent } ?? picked?.title
        let steps = abs(f.stepCount)
        f.detail = f.deck.map { $0.blockedReason ?? $0.targetName } ?? f.files.map(\.words)
            ?? (scrub.map { changes[$0.directory] == nil } == true ? "Reading the changes…" : nil)
            ?? picked?.detail ?? waitNote.map { steps > 1 ? "\(steps) times when you let go" : $0 }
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
        if case .agent(.startSession) = control.action {
            // What would start, and where, is on screen before the click.
            let session = selected
            picked = ("New \(newSession.kind.name) session", [session?.project, newSession.model, newSession.effort.map { "\($0) effort" }]
                .compactMap { $0 }.joined(separator: recognizer?.state.ring == nil ? " · " : ", "))
            let plan = session.map { SendPlan.start(newSession, in: $0.directory) }
            if let reason = plan.flatMap(agents.problem) ?? (session == nil ? "There’s no session whose folder a new one could start in." : nil) { block = reason }
            return
        }
        let number = holdNumber, app = target
        // A menu read while the app is not active can call anything switched off. It is read again
        // before the shortcut is pressed.
        var readsMenus = true
        if case .openApp = control.action { readsMenus = false }
        if readsMenus && input?.focusOwner != nil && hasAccessibility { return }
        track { [weak self] in
            guard let self, let reason = await self.actions.check(control, in: app), self.holdNumber == number else { return }
            // On the ring, only while the same slot is still picked.
            if self.recognizer?.state.ring != nil && self.recognizer?.ringPick != control { return }
            switch self.recognizer?.state.phase {
            case .armed, .needsConfirm, .picked: self.block = reason; self.compose()
            default: break
            }
        }
    }

    private func perform(_ control: Control) {
        // Choosing happens at once, so a click that follows finds what is on screen.
        if case .agent(let a) = control.action, let result = choose(a) {
            if case .failed(let reason) = result {
                block = reason
                record(control.label, .blocked, reason)
            }
            return
        }
        let number = holdNumber, app = target, profileName = heldProfile?.name ?? ""
        let waits = input?.focusOwner != nil && control.action.waitsForFocus
        if waits {
            deferred += 1
            // Still held: a step, a click, or a ring slot run by letting go of Command.
            if recognizer?.isFinished == false { waitNote = "Runs when you let go" }
        }
        let previous = !control.action.isQuick ? nil : waits ? deferredQueue : queue
        // The session on screen now, in case the list has been sorted again by the time this runs.
        let shown = selected?.id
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
                    result = await self.execute(control.action, control, in: app, shown: shown)
                } else {
                    result = .failed("Swaypad couldn’t give \(app.name) the keyboard back, so nothing was pressed. Click \(app.name) and try again.")
                }
            } else {
                result = await self.execute(control.action, control, in: app, shown: shown)
            }
            self.record(control.label, result.succeeded ? .fired : .blocked, result.message, profile: profileName, app: app.name, hold: number)
            guard self.holdNumber == number else { return }
            if case .microphone = control.action, result.succeeded {
                self.picked = ("Microphone", result.message == Microphone.mutedMessage ? "Muted" : "On")
            }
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

    private func execute(_ action: Action, _ control: Control, in app: FrontApp, shown: String?) async -> ActionResult {
        switch action {
        case .agent(let a): return await agent(a, app: app, shown: shown)
        case .sequence(let steps):
            guard !steps.isEmpty else { return .failed("This sequence has no steps. Add some in Controls.") }
            for (i, step) in steps.enumerated() {
                let result = await execute(step, control, in: app, shown: shown)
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

    private func agent(_ action: AgentAction, app: FrontApp, shown: String?) async -> ActionResult {
        // A session picked since then wins over the one that was on screen.
        let current = sessions.first { $0.id == selectedSessionID ?? shown } ?? sessions.first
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
            guard let s = current else { return .failed(none) }
            return await agents.open(s)
        case .openDiff:
            guard let s = current else { return .failed(none) }
            return await agents.openDiff(s)
        case .runSavedTest:
            guard let s = current else { return .failed(none) }
            guard let command = testCommands[s.directory], !command.isEmpty else {
                return .failed("No test command is saved for \(s.project). Add one under Coding agents.")
            }
            return await actions.perform(Control("Run saved test", symbol: "checkmark.diamond.fill", .shell(name: "\(s.project) test", command: command, directory: s.directory)), in: app)
        case .startSession:
            guard let s = current else { return .failed("There’s no session whose folder a new one could start in.") }
            return await agents.carryOut(SendPlan.start(newSession, in: s.directory))
        case .previousPrompt, .nextPrompt, .previousFile, .nextFile, .lowerEffort, .raiseEffort:
            return choose(action) ?? .failed("That can’t be chosen.")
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

    /// The actions that only choose something, or nil for any other.
    private func choose(_ action: AgentAction) -> ActionResult? {
        switch action {
        case .previousPrompt: choosePrompt(-1)
        case .nextPrompt: choosePrompt(1)
        case .previousFile: chooseFile(-1)
        case .nextFile: chooseFile(1)
        case .lowerEffort: changeEffort(-1)
        case .raiseEffort: changeEffort(1)
        case .nextNeedingAttention, .previousSession, .nextSession, .openSession, .openDiff, .runSavedTest, .reviewPermission, .startSession: nil
        }
    }

    /// One level up or down in what the chosen tool documents. An effort left to the tool counts as
    /// the middle.
    private func changeEffort(_ step: Int) -> ActionResult {
        let levels = NewSessionSettings.efforts(for: newSession.kind, model: newSession.model)
        guard !levels.isEmpty else { return .failed("\(newSession.kind.name) doesn’t list effort levels that Swaypad can set.") }
        let middle = levels.firstIndex(of: "medium") ?? levels.count / 2
        let now = newSession.effort.flatMap(levels.firstIndex) ?? middle
        newSession.effort = levels[min(levels.count - 1, max(0, now + step))]
        picked = ("Effort for new sessions", newSession.effort ?? "")
        compose()
        return .ok("Changed the effort.")
    }

    // MARK: Changed files

    private struct Scrub {
        var area: Area
        var directory: String
        /// Steps taken, counted even while git is still answering.
        var offset: Int
    }

    private func chooseFile(_ step: Int) -> ActionResult {
        guard isHeld, let area = recognizer?.state.area else { return .failed("A file is chosen while the key is held.") }
        guard let session = selected else { return .failed("No agent sessions yet. Turn on an integration under Coding agents.") }
        let directory = session.directory
        choice = nil
        if scrub?.directory == directory { scrub?.offset += step; scrub?.area = area }
        else { scrub = Scrub(area: area, directory: directory, offset: step > 0 ? 0 : -1) }
        if let known = changes[directory] {
            compose()
            return known.problem.map { .failed($0) } ?? .ok("Chose a file.")
        }
        if asking.insert(directory).inserted {
            let number = holdNumber
            track { [weak self] in
                guard let list = await self?.agents.changedFiles(in: directory), let self, self.holdNumber == number, self.isHeld else { return }
                self.changes[directory] = list
                if self.scrub?.directory == directory, let problem = list.problem {
                    self.block = problem
                    self.record("Changed files", .blocked, problem)
                }
                self.compose()
            }
        }
        compose()
        return .ok("Reading the changes.")
    }

    /// A click while holding, with a file chosen.
    private func open(_ scrub: Scrub, _ recognizer: inout GestureRecognizer) {
        func refuse(_ reason: String) {
            block = reason
            record("Open file", .blocked, reason)
            compose()
        }
        guard let list = changes[scrub.directory] else { return refuse("Still reading the changes. Click again in a moment.") }
        guard let chosen = list.scrub(scrub.offset) else { return refuse(list.problem ?? "There is no file to open.") }
        let file = URL(fileURLWithPath: scrub.directory).appendingPathComponent(chosen.path)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder), !isFolder.boolValue else {
            return refuse("That file was deleted, so there is nothing to open.")
        }
        self.scrub = nil
        block = nil
        recognizer.claimClick(label: "Open file")
        self.recognizer = recognizer
        if hapticsEnabled { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        let number = holdNumber, app = target.name, profile = heldProfile?.name ?? ""
        // The editor takes the keyboard, so it waits until Swaypad has given it back.
        let waits = input?.focusOwner != nil
        if waits { waitNote = "Opens when you let go" }
        compose()
        track { [weak self] in
            guard let self else { return }
            if waits {
                _ = await self.input?.focusReturned()
                guard !self.droppedHolds.contains(number) else { return }
            }
            let result = await self.agents.openFile(file, ChangeList.looksBinary(file))
            self.record("Open file", result.succeeded ? .fired : .blocked, result.message, profile: profile, app: app)
            guard self.holdNumber == number, !result.succeeded else { return }
            self.block = result.message
            self.field.phase = .blocked(reason: result.message)
        }
    }

    // MARK: The prompt deck

    private struct Choice {
        var index: Int
        var area: Area
        /// The prompt as it was chosen, with the selection already in it.
        var prompt: SavedPrompt
        /// Why its text can't be used.
        var problem: String?
        var session: String?
    }

    private static let selectionLimit = 4000

    private func choosePrompt(_ step: Int) -> ActionResult {
        let all = prompts
        guard isHeld, let area = recognizer?.state.area else { return .failed("A prompt is chosen while the key is held.") }
        guard !all.isEmpty else { return .failed("There are no saved prompts. Add one under Coding agents.") }
        let index = choice.map { (($0.index + step) % all.count + all.count) % all.count } ?? (step > 0 ? 0 : all.count - 1)
        var prompt = all[index], problem: String?
        if prompt.text.contains(SavedPrompt.selectionMark) {
            if let selection, selection.count <= Self.selectionLimit {
                prompt.text = prompt.text.replacingOccurrences(of: SavedPrompt.selectionMark, with: SavedPrompt.visible(selection))
            } else if selection != nil {
                problem = "The selection is too long to show in full. Select less than \(Self.selectionLimit) characters."
            } else if !hasAccessibility {
                problem = "Reading the selection needs Accessibility. Turn it on for Swaypad in System Settings."
            } else {
                problem = "Nothing was selected when you pressed the key, or that app doesn’t say what is."
            }
        }
        scrub = nil
        choice = Choice(index: index, area: area, prompt: prompt, problem: problem, session: selected?.id)
        compose()
        return .ok("Chose a prompt.")
    }

    private func deck(_ choice: Choice) -> DeckState {
        let session = choice.session.flatMap { id in sessions.first { $0.id == id } }
        var state = DeckState(index: choice.index, count: prompts.count, title: choice.prompt.title, text: choice.prompt.text,
                              targetName: session?.project ?? "No session", targetKind: session?.kind)
        var reason: String?
        switch choice.prompt.target {
        case .selected:
            if let session, let entry = agents.store.entry(session) {
                reason = agents.problem(with: SendPlan.send(choice.prompt.text, to: entry))
            } else {
                reason = "There’s no agent session to send this to."
            }
        case .newSession:
            state.targetKind = newSession.kind
            state.targetName = "New \(newSession.kind.name) session" + (session.map { " in \($0.project)" } ?? "")
            if let session {
                reason = agents.problem(with: SendPlan.start(newSession, message: choice.prompt.text, in: session.directory))
            } else {
                reason = "There’s no session whose folder a new one could start in."
            }
        }
        state.blockedReason = choice.problem ?? reason
        return state
    }

    public func deckWasShown(_ deck: DeckState) { shownDeck = deck }

    /// A click while holding, with a prompt chosen. Sends exactly what is on screen, or says why not.
    private func send(_ choice: Choice, _ recognizer: inout GestureRecognizer) {
        let state = deck(choice)
        let refusal = state.blockedReason ?? (shownDeck == state ? nil : "The whole message wasn’t on screen yet, so nothing was sent.")
        if let refusal {
            block = refusal
            record("Send prompt", .blocked, refusal)
            return compose()
        }
        guard let session = sessions.first(where: { $0.id == choice.session }) else { return }
        self.choice = nil
        block = nil
        recognizer.claimClick(label: "Send prompt")
        self.recognizer = recognizer
        if hapticsEnabled { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }

        let number = holdNumber, app = target.name, profile = heldProfile?.name ?? ""
        let text = choice.prompt.text
        let plan: SendPlan? = choice.prompt.target == .newSession ? .start(newSession, message: text, in: session.directory) : nil
        // A Terminal window takes the keyboard, so it waits until Swaypad has given it back.
        var opensWindow = choice.prompt.target == .newSession && newSession.kind != .t3
        if plan == nil, let entry = agents.store.entry(session), case .terminal = SendPlan.send(text, to: entry) { opensWindow = true }
        let waits = opensWindow && input?.focusOwner != nil
        if waits { waitNote = "Sends when you let go" }
        compose()
        track { [weak self] in
            guard let self else { return }
            if waits {
                _ = await self.input?.focusReturned()
                guard !self.droppedHolds.contains(number) else { return }
            }
            let result = if let plan { await self.agents.carryOut(plan) } else { await self.agents.send(text, to: session) }
            self.record("Send prompt", result.succeeded ? .fired : .blocked, result.message, profile: profile, app: app)
            guard self.holdNumber == number, !result.succeeded else { return }
            self.block = result.message
            self.field.phase = .blocked(reason: result.message)
        }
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
        // While the key is held, nothing changes place under the finger. New sessions join at the end.
        let next = isHeld ? Self.held(order: sessions, latest: agents.sessions) : agents.sessions
        if next != sessions { sessions = next }
        refreshIntegrations()
        updateAwake()
        if choice != nil { compose() } // what the target is doing may have changed
    }

    static func held(order: [AgentSession], latest: [AgentSession]) -> [AgentSession] {
        func key(_ s: AgentSession) -> String { "\(s.kind.rawValue)/\(s.id)" }
        var rest = Dictionary(latest.map { (key($0), $0) }, uniquingKeysWith: { a, _ in a })
        let kept = order.compactMap { rest.removeValue(forKey: key($0)) }
        return kept + latest.filter { rest[key($0)] != nil }
    }

    private func refreshIntegrations() {
        let git = "“Open changes” comes from git, not from the agent."
        let next = AgentKind.allCases.map { kind in
            let installed = kind == .t3 ? defaults.bool(forKey: "t3Enabled") : agents.installer.isInstalled(kind)
            let silent = installed && kind != .t3 && !agents.heardFrom.contains(kind) ? "Turned on, but no events have arrived yet. " : ""
            let (capability, limitation): (String, String) = switch kind {
            case .claudeCode: ("Reports working, waiting, finished and failed turns, and the full permission request.",
                               "Can’t focus a session’s existing window, and never approves anything.")
            case .codex: ("Reports working and finished turns and permission requests.",
                          "Run /hooks in Codex and trust the Swaypad entries, or nothing arrives. Questions and failed turns aren’t reported.")
            case .t3: ("Reads thread status with the t3 command and opens threads by their link.",
                       "Only for project folders Swaypad already knows. T3 Code doesn’t give out permission request text.")
            case .grok: ("Reports working and finished turns from the terminal and the desktop app, and failed ones.",
                         "Neither reports permission requests, so “needs permission” may never show. A desktop chat can’t be opened from outside, only the app.")
            case .antigravity: ("Reports a new conversation, working and finished turns, and failed ones.",
                                "It has no permission or session-closed event, so a request is never shown, and Open may start a second copy of a conversation that is still open.")
            case .copilot: ("Reports working and finished turns, permission prompts and questions.",
                            "The request’s text isn’t reported. Open resumes a session only after Copilot said it closed.")
            case .droid: ("Reports working and finished turns, permission prompts and idle sessions.",
                          "The request’s text and failed turns aren’t reported. Open resumes a session only after Droid said it closed.")
            case .kiro: ("Reports working and finished turns and permission requests. Needs Kiro CLI 3.4 or later for requests.",
                         "Failed turns and questions aren’t reported. Open resumes a session only after Kiro said it closed.")
            case .openCode: ("A small plugin reports working, finished and failed turns, and that permission is wanted.",
                             "Written for OpenCode’s current plugin API and not yet tried with OpenCode. No request text, and one session can’t be opened from outside.")
            }
            return AgentIntegration(kind: kind, isInstalled: installed, capability: "\(capability) \(git)", limitation: silent + limitation,
                                    isAvailable: available.contains(kind))
        }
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
    public func save(_ ring: Ring) { store.saveRing(ring); profilesChanged() }
    public func resetRing() { store.resetRing(); profilesChanged() }
    public func delete(_ id: String) { store.delete(id); profilesChanged() }
    public func menuCommands(for bundleID: String?) async -> [MenuCommand] {
        guard system.isTrusted, let bundleID, let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return [] }
        return await Menus.commands(of: app.processIdentifier)
    }
    public func exportProfiles(_ ids: [String]) throws -> Data { try store.export(ids) }
    public func exportRing() throws -> Data { try store.export([], ring: true) }
    public func importProfiles(_ data: Data) throws -> [Profile] { try store.validateImport(data) }
    public func conflicts(for profile: Profile) -> [Conflict] {
        var now = snapshot ?? system.snapshot()
        now.hasAccessibility = hasAccessibility || now.hasAccessibility
        return ConflictDetector.profile(profile, among: profiles, now)
    }

    // MARK: Proposals

    private func loadProposals() {
        let waiting = ProposalStore(paths: paths).load() + opened
        if waiting != proposals { proposals = waiting }
    }

    /// A layout file the user opened. It waits in the same review as a suggestion; nothing is
    /// saved until they accept it.
    public func openLayout(_ data: Data, file name: String) throws -> ProfileProposal {
        let proposal = try ProposalStore(paths: paths).read(data, file: name)
        // Opening the same file again replaces the one already waiting.
        opened.removeAll { $0.file == proposal.file && $0.profiles == proposal.profiles && $0.ring == proposal.ring }
        opened = opened.suffix(4) + [proposal]
        loadProposals()
        return proposal
    }

    /// Adds what was shown, as new layouts. No layout is replaced; a ring takes the place of the ring.
    public func accept(_ proposal: ProfileProposal) {
        guard let shown = proposals.first(where: { $0.id == proposal.id }), shown == proposal else { return }
        for var profile in shown.profiles {
            if store.profiles.contains(where: { $0.id == profile.id }) { profile.id = UUID().uuidString }
            store.save(profile)
        }
        if let ring = shown.ring, ring.slots.contains(where: { $0 != nil }) { store.saveRing(ring) }
        profilesChanged()
        reject(proposal)
    }

    public func reject(_ proposal: ProfileProposal) {
        ProposalStore(paths: paths).remove(proposal.id)
        opened.removeAll { $0.id == proposal.id }
        proposals.removeAll { $0.id == proposal.id }
    }

    private func profilesChanged() {
        profiles = store.profiles
        ring = store.ring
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
    /// Running a saved command or starting a session always takes a confirming click, whatever the
    /// profile says.
    var guardingTests: Profile {
        func guarded(_ c: Control?) -> Control? {
            guard var c, c.action.needsClick else { return c }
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
        if p.click?.action.needsClick == true { p.click = nil }
        return p
    }
}

extension Profile {
    var hasPromptDeck: Bool {
        controls.contains { $0.control.action.choosesPrompt }
    }
}

extension Action {
    var choosesPrompt: Bool {
        switch self {
        case .agent(.previousPrompt), .agent(.nextPrompt): true
        case .sequence(let steps): steps.contains { $0.choosesPrompt }
        default: false
        }
    }
    var needsClick: Bool {
        switch self {
        case .agent(.runSavedTest), .agent(.startSession): true
        case .sequence(let steps): steps.contains { $0.needsClick }
        default: false
        }
    }
    /// Done in a moment, so these are run one after another.
    var isQuick: Bool {
        switch self {
        case .keystroke, .text, .menu, .media, .microphone, .window, .agent(.previousSession), .agent(.nextSession), .agent(.nextNeedingAttention),
             .agent(.previousPrompt), .agent(.nextPrompt), .agent(.previousFile), .agent(.nextFile),
             .agent(.lowerEffort), .agent(.raiseEffort): true
        default: false
        }
    }
}

extension FileScrub {
    /// What git counted, in a few characters.
    var words: String {
        if isUntracked { return "New file" }
        guard let added, let removed else { return "Binary file" }
        return "+\(added) −\(removed)"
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
