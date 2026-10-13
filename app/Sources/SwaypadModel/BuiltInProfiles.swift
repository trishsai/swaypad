import Foundation

/// What Swaypad does before anyone edits anything.
///
/// One grammar in every app: the right edge is volume, the left edge is size, the top edge switches,
/// the bottom edge travels, the middle does one-off things. Every shortcut here is marked verified in
/// docs/research/shortcuts.md; anything that could not be verified is left out rather than guessed.
public enum BuiltInProfiles {
    public static let systemID = "system", agentsID = "agents"

    public static let all: [Profile] = [everywhere, safari, chrome, arc, t3Code, claude, vscode, xcode,
                                       terminal, claudeCodeTerminal, iterm, claudeCodeITerm, ghostty, claudeCodeGhostty, warp,
                                       writing, resolve, finalCut, figma, blender, zoomMeeting, teams, agents]

    private static let volume = FieldAxis.continuous(.volume)

    // MARK: Pieces

    private static func key(_ label: String, _ symbol: String, _ stroke: KeyStroke, _ commit: Commit = .release) -> Control {
        Control(label, symbol: symbol, .keystroke(stroke), commit: commit)
    }
    /// Two opposed shortcuts stepped along an edge.
    private static func steps(_ a: (String, String, KeyStroke), _ b: (String, String, KeyStroke)) -> FieldAxis {
        .pair(negative: key(a.0, a.1, a.2, .step), positive: key(b.0, b.1, b.2, .step))
    }
    private static func zoom(plus: String = "⌘+", _ out: String = "Zoom out", _ in: String = "Zoom in") -> FieldAxis {
        steps((out, "minus.magnifyingglass", KeyStroke("⌘-", keyCode: 27, command: true)), (`in`, "plus.magnifyingglass", KeyStroke(plus, keyCode: 24, command: true)))
    }
    private static let textSize = steps(("Smaller text", "textformat.size.smaller", KeyStroke("⌘-", keyCode: 27, command: true)),
                                        ("Bigger text", "textformat.size.larger", KeyStroke("⌘+", keyCode: 24, command: true)))
    private static func tabs(_ prev: KeyStroke, _ next: KeyStroke) -> FieldAxis {
        steps(("Previous tab", "square.on.square", prev), ("Next tab", "square.on.square", next))
    }
    private static let controlTab = tabs(KeyStroke("⌃⇧⇥", keyCode: 48, shift: true, control: true), KeyStroke("⌃⇥", keyCode: 48, control: true))
    private static let commandOptionArrows = tabs(KeyStroke("⌥⌘←", keyCode: 123, command: true, option: true), KeyStroke("⌥⌘→", keyCode: 124, command: true, option: true))
    private static let frames = steps(("Previous frame", "backward.frame.fill", KeyStroke("←", keyCode: 123)), ("Next frame", "forward.frame.fill", KeyStroke("→", keyCode: 124)))
    private static let pages = steps(("Page up", "arrow.up.to.line", KeyStroke("⌘Page Up", keyCode: 116, command: true)), ("Page down", "arrow.down.to.line", KeyStroke("⌘Page Down", keyCode: 121, command: true)))
    private static let backForward = (back: KeyStroke("⌘[", keyCode: 33, command: true), forward: KeyStroke("⌘]", keyCode: 30, command: true))
    private static let commandShiftBrackets = (previous: KeyStroke("⇧⌘[", keyCode: 33, command: true, shift: true), next: KeyStroke("⇧⌘]", keyCode: 30, command: true, shift: true))
    private static let panes = FieldAxis.pair(negative: key("Previous pane", "rectangle.split.2x1", KeyStroke("⌘[", keyCode: 33, command: true), .step),
                                              positive: key("Next pane", "rectangle.split.2x1", KeyStroke("⌘]", keyCode: 30, command: true), .step))
    private static let splitPane = key("Split pane", "rectangle.split.2x1.fill", KeyStroke("⌘D", keyCode: 2, command: true))
    /// Up goes back to the previous one, the way the text above the prompt does.
    private static func jumps(_ thing: String, _ up: KeyStroke, _ down: KeyStroke) -> FieldAxis {
        .pair(negative: key("Next \(thing)", "bookmark", down), positive: key("Previous \(thing)", "bookmark", up))
    }
    private static let commandArrows = (up: KeyStroke("⌘↑", keyCode: 126, command: true), down: KeyStroke("⌘↓", keyCode: 125, command: true))

    private static func browser(_ id: String, _ name: String, _ bundleIDs: [String], tabs: FieldAxis) -> Profile {
        Profile(id: id, name: name, mode: .browser, bundleIDs: bundleIDs,
                centre: Field(vertical: .pair(negative: nil, positive: key("Reopen tab", "arrow.uturn.backward", KeyStroke("⇧⌘T", keyCode: 17, command: true, shift: true))),
                              horizontal: .pair(negative: key("Back", "arrow.left", KeyStroke("⌘[", keyCode: 33, command: true)), positive: key("Forward", "arrow.right", KeyStroke("⌘]", keyCode: 30, command: true)))),
                edges: Edges(left: zoom(), right: volume, top: tabs), isBuiltIn: true)
    }

    // MARK: System

    static let everywhere = Profile(id: systemID, name: "Everywhere", mode: .system, bundleIDs: [],
        centre: Field(vertical: .pair(negative: Control("Screenshot", symbol: "camera.viewfinder", .screenshot), positive: Control("Fill screen", symbol: "rectangle.fill", .window(.maximize))),
                      horizontal: .pair(negative: Control("Left half", symbol: "rectangle.lefthalf.filled", .window(.left)), positive: Control("Right half", symbol: "rectangle.righthalf.filled", .window(.right)))),
        edges: Edges(left: .continuous(.brightness), right: volume,
                     top: .pair(negative: Control("Previous track", symbol: "backward.fill", .media(.previous)), positive: Control("Next track", symbol: "forward.fill", .media(.next)))),
        click: Control("Play or pause", symbol: "playpause.fill", .media(.playPause)), isBuiltIn: true)

    // MARK: Browsers

    static let safari = browser("safari", "Safari", ["com.apple.Safari"], tabs: controlTab)
    static let chrome = browser("chrome", "Google Chrome", ["com.google.Chrome"], tabs: commandOptionArrows)
    /// Arc uses ⌥⌘←/→ for Spaces, so tabs need the up and down arrows.
    static let arc = browser("arc", "Arc", ["company.thebrowser.Browser"], tabs: tabs(KeyStroke("⌥⌘↑", keyCode: 126, command: true, option: true), KeyStroke("⌥⌘↓", keyCode: 125, command: true, option: true)))

    // MARK: T3 Code and Claude

    /// T3 Code's default keybindings. ⌘K and ⌘D are left out: with its terminal focused the first
    /// clears it and the second splits it.
    static let t3Code = Profile(id: "t3code", name: "T3 Code", mode: .code, bundleIDs: ["com.t3tools.t3code"],
        centre: Field(vertical: .pair(negative: key("Terminal", "terminal", KeyStroke("⌘J", keyCode: 38, command: true)),
                                      positive: key("Expand right panel", "arrow.up.left.and.arrow.down.right", KeyStroke("⌥⌘E", keyCode: 14, command: true, option: true))),
                      horizontal: .pair(negative: key("Sidebar", "sidebar.left", KeyStroke("⌘B", keyCode: 11, command: true)),
                                        positive: key("Right panel", "sidebar.right", KeyStroke("⌥⌘B", keyCode: 11, command: true, option: true)))),
        edges: Edges(left: zoom(plus: "⌘="), right: volume,
                     top: steps(("Previous thread", "bubble.left.and.bubble.right", commandShiftBrackets.previous), ("Next thread", "bubble.left.and.bubble.right", commandShiftBrackets.next)),
                     bottom: steps(("Previous view", "arrow.left", backForward.back), ("Next view", "arrow.right", backForward.forward))),
        click: key("Go to file", "doc.text.magnifyingglass", KeyStroke("⌘P", keyCode: 35, command: true)), isBuiltIn: true)

    /// The Claude desktop app, from the shortcuts in its own menus. Changes is in its Code tab.
    static let claude = Profile(id: "claude", name: "Claude", mode: .code, bundleIDs: ["com.anthropic.claudefordesktop"],
        centre: Field(vertical: .pair(negative: key("Changes", "plus.forwardslash.minus", KeyStroke("⇧⌘D", keyCode: 2, command: true, shift: true)),
                                      positive: key("New chat", "square.and.pencil", KeyStroke("⌘N", keyCode: 45, command: true))),
                      horizontal: .pair(negative: key("Sidebar", "sidebar.left", KeyStroke("⌘B", keyCode: 11, command: true)),
                                        positive: key("Search", "magnifyingglass", KeyStroke("⇧⌘K", keyCode: 40, command: true, shift: true)))),
        edges: Edges(left: zoom(), right: volume,
                     top: steps(("Previous chat", "bubble.left.and.bubble.right", commandShiftBrackets.previous), ("Next chat", "bubble.left.and.bubble.right", commandShiftBrackets.next)),
                     bottom: steps(("Previous view", "arrow.left", backForward.back), ("Next view", "arrow.right", backForward.forward))),
        isBuiltIn: true)

    // MARK: Code

    static let vscode = Profile(id: "vscode", name: "VS Code and Cursor", mode: .code, bundleIDs: ["com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92"],
        centre: Field(vertical: .pair(negative: key("Terminal", "terminal", KeyStroke("⌃`", keyCode: 50, control: true)), positive: key("Reopen editor", "arrow.uturn.backward", KeyStroke("⇧⌘T", keyCode: 17, command: true, shift: true)))),
        edges: Edges(left: zoom(plus: "⌘="), right: volume, top: commandOptionArrows,
                     bottom: steps(("Previous problem", "exclamationmark.triangle", KeyStroke("⇧F8", keyCode: 100, shift: true)), ("Next problem", "exclamationmark.triangle", KeyStroke("F8", keyCode: 100)))),
        isBuiltIn: true)
    static let xcode = Profile(id: "xcode", name: "Xcode", mode: .code, bundleIDs: ["com.apple.dt.Xcode"],
        centre: Field(vertical: .pair(negative: nil, positive: key("Open quickly", "magnifyingglass", KeyStroke("⇧⌘O", keyCode: 31, command: true, shift: true))),
                      horizontal: .pair(negative: nil, positive: key("Run tests", "checkmark.diamond", KeyStroke("⌘U", keyCode: 32, command: true), .confirm))),
        edges: Edges(left: textSize, right: volume, top: tabs(KeyStroke("⇧⌘[", keyCode: 33, command: true, shift: true), KeyStroke("⇧⌘]", keyCode: 30, command: true, shift: true)),
                     bottom: steps(("Previous issue", "exclamationmark.triangle", KeyStroke("⇧⌘'", keyCode: 39, command: true, shift: true)), ("Next issue", "exclamationmark.triangle", KeyStroke("⌘'", keyCode: 39, command: true)))),
        isBuiltIn: true)
    static let terminal = Profile(id: "terminal", name: "Terminal", mode: .code, bundleIDs: ["com.apple.Terminal"],
        centre: Field(vertical: jumps("mark", commandArrows.up, commandArrows.down)),
        edges: Edges(left: textSize, right: volume, top: terminalTabs, bottom: pages), click: splitPane, isBuiltIn: true)
    static let iterm = Profile(id: "iterm", name: "iTerm2", mode: .code, bundleIDs: ["com.googlecode.iterm2"],
        centre: Field(vertical: jumps("mark", KeyStroke("⇧⌘↑", keyCode: 126, command: true, shift: true), KeyStroke("⇧⌘↓", keyCode: 125, command: true, shift: true)), horizontal: panes),
        edges: Edges(right: volume, top: iTermTabs), click: splitPane, isBuiltIn: true)
    static let ghostty = Profile(id: "ghostty", name: "Ghostty", mode: .code, bundleIDs: ["com.mitchellh.ghostty"],
        centre: Field(vertical: jumps("prompt", commandArrows.up, commandArrows.down), horizontal: panes),
        edges: Edges(left: textSize, right: volume, top: tabs(commandShiftBrackets.previous, commandShiftBrackets.next), bottom: pages), click: splitPane, isBuiltIn: true)
    static let warp = Profile(id: "warp", name: "Warp", mode: .code, bundleIDs: ["dev.warp.Warp-Stable"],
        centre: Field(horizontal: panes),
        edges: Edges(left: steps(("Smaller text", "textformat.size.smaller", KeyStroke("⌘-", keyCode: 27, command: true)),
                                 ("Bigger text", "textformat.size.larger", KeyStroke("⌘=", keyCode: 24, command: true))),
                     right: volume, top: tabs(commandShiftBrackets.previous, commandShiftBrackets.next),
                     bottom: steps(("Previous block", "square.stack", commandArrows.up), ("Next block", "square.stack", commandArrows.down))),
        click: splitPane, isBuiltIn: true)

    private static let iTermTabs = tabs(KeyStroke("⌘←", keyCode: 123, command: true), KeyStroke("⌘→", keyCode: 124, command: true))

    // MARK: Claude Code in a terminal

    // Swaypad never guesses that Claude Code is running, so these have no app until the user
    // turns one on. Nothing here presses Return, Tab or Shift+Tab, or anything that could approve.

    /// Terminal only documents Control+Shift+Tab for the previous tab. With one tab open that could
    /// reach Claude Code as Shift+Tab, its permission key, so both Terminal layouts choose the menu
    /// command instead. The titles are the English ones.
    private static let terminalTabs = FieldAxis.pair(
        negative: Control("Previous tab", symbol: "square.on.square", .menu(path: ["Window", "Show Previous Tab"]), commit: .step),
        positive: Control("Next tab", symbol: "square.on.square", .menu(path: ["Window", "Show Next Tab"]), commit: .step))
    static let claudeCodeTerminal = claudeCode("claude-code-terminal", "Claude Code in Terminal", textSize: textSize, tabs: terminalTabs)
    static let claudeCodeITerm = claudeCode("claude-code-iterm", "Claude Code in iTerm2", textSize: nil, tabs: iTermTabs)
    static let claudeCodeGhostty = claudeCode("claude-code-ghostty", "Claude Code in Ghostty", textSize: textSize,
        tabs: tabs(commandShiftBrackets.previous, commandShiftBrackets.next))

    private static func claudeCode(_ id: String, _ name: String, textSize: FieldAxis?, tabs: FieldAxis) -> Profile {
        Profile(id: id, name: name, mode: .code, bundleIDs: [],
            centre: Field(vertical: .pair(negative: key("Interrupt Claude", "stop.circle", KeyStroke("Esc", keyCode: 53), .confirm),
                                          positive: key("Task list", "checklist", KeyStroke("⌃T", keyCode: 17, control: true))),
                          horizontal: .pair(negative: key("Search history", "clock.arrow.circlepath", KeyStroke("⌃R", keyCode: 15, control: true)),
                                            positive: key("Run in background", "arrow.down.right.and.arrow.up.left", KeyStroke("⌃B", keyCode: 11, control: true)))),
            edges: Edges(left: textSize, right: volume, top: tabs,
                         bottom: steps(("Scroll up", "arrow.up.to.line", KeyStroke("Page Up", keyCode: 116)), ("Scroll down", "arrow.down.to.line", KeyStroke("Page Down", keyCode: 121)))),
            click: key("Transcript", "doc.text.magnifyingglass", KeyStroke("⌃O", keyCode: 31, control: true)), isBuiltIn: true)
    }

    /// A terminal and the Claude Code layout that can take its place.
    public struct TerminalChoice: Sendable {
        public let terminal: Profile, claudeCode: String
        public func covers(_ id: String) -> Bool { id == terminal.id || id == claudeCode }
        public func usesClaudeCode(_ profiles: [Profile]) -> Bool {
            profiles.contains { p in p.id == claudeCode && terminal.bundleIDs.allSatisfy(p.bundleIDs.contains) }
        }
        /// The Claude Code layout switched on or off. Whatever the user changed in it is kept.
        public func switching(_ layout: Profile, on: Bool) -> Profile {
            var p = layout
            p.bundleIDs = on ? terminal.bundleIDs : []
            return p
        }
    }
    public static let terminalChoices = [TerminalChoice(terminal: terminal, claudeCode: claudeCodeTerminal.id),
                                         TerminalChoice(terminal: iterm, claudeCode: claudeCodeITerm.id),
                                         TerminalChoice(terminal: ghostty, claudeCode: claudeCodeGhostty.id)]
    /// The choice a terminal or Claude Code layout belongs to.
    public static func terminalChoice(for id: String) -> TerminalChoice? { terminalChoices.first { $0.covers(id) } }

    // MARK: Writing

    /// The insertion point moves like a slide along a phone's space bar. These are the standard macOS
    /// text keys, so they work in any editor that uses the system's text handling.
    static let writing = Profile(id: "writing", name: "Writing", mode: .creative,
        bundleIDs: ["com.apple.TextEdit", "com.apple.Notes", "com.apple.iWork.Pages", "com.apple.Pages", "com.microsoft.Word",
                    "md.obsidian", "net.shinyfrog.bear", "pro.writer.mac", "com.ulyssesapp.mac"],
        centre: Field(vertical: .pair(negative: key("Line down", "arrow.down", KeyStroke("↓", keyCode: 125), .step), positive: key("Line up", "arrow.up", KeyStroke("↑", keyCode: 126), .step)),
                      horizontal: steps(("Left", "arrow.left", KeyStroke("←", keyCode: 123)), ("Right", "arrow.right", KeyStroke("→", keyCode: 124))), free: true),
        edges: Edges(left: steps(("Undo", "arrow.uturn.backward", KeyStroke("⌘Z", keyCode: 6, command: true)), ("Redo", "arrow.uturn.forward", KeyStroke("⇧⌘Z", keyCode: 6, command: true, shift: true))),
                     right: volume,
                     top: steps(("Previous word", "textformat.abc", KeyStroke("⌥←", keyCode: 123, option: true)), ("Next word", "textformat.abc", KeyStroke("⌥→", keyCode: 124, option: true))),
                     bottom: steps(("Select left", "character.cursor.ibeam", KeyStroke("⇧⌥←", keyCode: 123, shift: true, option: true)), ("Select right", "character.cursor.ibeam", KeyStroke("⇧⌥→", keyCode: 124, shift: true, option: true)))),
        isBuiltIn: true)

    // MARK: The ring

    public static let ring = Ring([
        Control("Screenshot", symbol: "camera.viewfinder", .screenshot),
        Control("Mute microphone", symbol: "mic.slash.fill", .microphone),
        Control("Play or pause", symbol: "playpause.fill", .media(.playPause)),
        app("Calendar", "calendar", "com.apple.iCal"),
        app("Terminal", "terminal", "com.apple.Terminal"),
        app("Notes", "note.text", "com.apple.Notes"),
        app("Safari", "safari", "com.apple.Safari"),
        app("Finder", "folder", "com.apple.finder"),
    ])

    private static func app(_ name: String, _ symbol: String, _ bundleID: String) -> Control {
        Control(name, symbol: symbol, .openApp(bundleID: bundleID, name: name))
    }

    // MARK: Creative

    static let resolve = Profile(id: "resolve", name: "DaVinci Resolve", mode: .creative, bundleIDs: ["com.blackmagic-design.DaVinciResolve"],
        centre: Field(horizontal: .pair(negative: key("Play back", "backward.fill", KeyStroke("J", keyCode: 38)), positive: key("Play forward", "forward.fill", KeyStroke("L", keyCode: 37)))),
        edges: Edges(left: zoom(plus: "⌘="), right: volume, bottom: frames), click: key("Stop", "stop.fill", KeyStroke("K", keyCode: 40)), isBuiltIn: true)
    static let finalCut = Profile(id: "finalcut", name: "Final Cut Pro", mode: .creative, bundleIDs: ["com.apple.FinalCut"],
        centre: Field(horizontal: .pair(negative: key("Play back", "backward.fill", KeyStroke("J", keyCode: 38)), positive: key("Play forward", "forward.fill", KeyStroke("L", keyCode: 37)))),
        edges: Edges(left: zoom(), right: volume, bottom: frames), click: key("Stop", "stop.fill", KeyStroke("K", keyCode: 40)), isBuiltIn: true)
    static let figma = Profile(id: "figma", name: "Figma", mode: .creative, bundleIDs: ["com.figma.Desktop"], centre: Field(),
        edges: Edges(left: zoom(), right: volume,
                     bottom: steps(("Undo", "arrow.uturn.backward", KeyStroke("⌘Z", keyCode: 6, command: true)), ("Redo", "arrow.uturn.forward", KeyStroke("⇧⌘Z", keyCode: 6, command: true, shift: true)))),
        isBuiltIn: true)
    static let blender = Profile(id: "blender", name: "Blender", mode: .creative, bundleIDs: ["org.blenderfoundation.blender"],
        centre: Field(),
        edges: Edges(left: steps(("Zoom out", "minus.magnifyingglass", KeyStroke("⌃-", keyCode: 27, control: true)), ("Zoom in", "plus.magnifyingglass", KeyStroke("⌃=", keyCode: 24, control: true))), right: volume, bottom: frames),
        click: key("Play", "play.fill", KeyStroke("Space", keyCode: 49)), isBuiltIn: true)

    // MARK: Meetings. The label names the app, so it is always clear which call is muted.

    static let zoomMeeting = Profile(id: "zoom", name: "Zoom", mode: .meeting, bundleIDs: ["us.zoom.xos"], centre: Field(), edges: Edges(right: volume),
        click: key("Mute or unmute in Zoom", "mic.fill", KeyStroke("⇧⌘A", keyCode: 0, command: true, shift: true)), isBuiltIn: true)
    static let teams = Profile(id: "teams", name: "Microsoft Teams", mode: .meeting, bundleIDs: ["com.microsoft.teams2"],
        centre: Field(vertical: .pair(negative: key("Camera", "video.fill", KeyStroke("⇧⌘O", keyCode: 31, command: true, shift: true)), positive: key("Share tray", "rectangle.on.rectangle", KeyStroke("⇧⌘E", keyCode: 14, command: true, shift: true), .confirm))),
        edges: Edges(right: volume), click: key("Mute or unmute in Teams", "mic.fill", KeyStroke("⇧⌘M", keyCode: 46, command: true, shift: true)), isBuiltIn: true)

    // MARK: Coding agents. From any app, by holding Shift as well.

    static let agents = Profile(id: agentsID, name: "Coding agents", mode: .agents, bundleIDs: [],
        centre: Field(vertical: .pair(negative: Control("New session", symbol: "plus.rectangle.fill", .agent(.startSession), commit: .confirm), positive: Control("Read request", symbol: "hand.raised.fill", .agent(.reviewPermission))),
                      horizontal: .pair(negative: Control("Open changes", symbol: "plus.forwardslash.minus", .agent(.openDiff)), positive: Control("Open session", symbol: "arrow.up.forward.app.fill", .agent(.openSession)))),
        edges: Edges(left: .pair(negative: Control("Previous prompt", symbol: "text.bubble.fill", .agent(.previousPrompt), commit: .step), positive: Control("Next prompt", symbol: "text.bubble.fill", .agent(.nextPrompt), commit: .step)),
                     right: volume, top: .pair(negative: Control("Previous session", symbol: "rectangle.stack.fill", .agent(.previousSession), commit: .step), positive: Control("Next session", symbol: "rectangle.stack.fill", .agent(.nextSession), commit: .step)),
                     bottom: .pair(negative: Control("Previous file", symbol: "doc.text.fill", .agent(.previousFile), commit: .step), positive: Control("Next file", symbol: "doc.text.fill", .agent(.nextFile), commit: .step))),
        click: Control("Next needing you", symbol: "bell.badge.fill", .agent(.nextNeedingAttention)), isBuiltIn: true)
}
