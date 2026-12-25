import Foundation

/// What Swaypad does before anyone edits anything.
///
/// One grammar in every app: the right edge is volume, the left edge is size, the top edge switches,
/// the bottom edge travels, the middle does one-off things. Every shortcut here is marked verified in
/// docs/research/shortcuts.md; anything that could not be verified is left out rather than guessed.
public enum BuiltInProfiles {
    public static let systemID = "system", agentsID = "agents"

    public static let all: [Profile] = [everywhere, safari, chrome, arc, vscode, xcode, terminal, iterm, ghostty, resolve, finalCut, figma, blender, zoomMeeting, teams, agents]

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
        centre: Field(vertical: .pair(negative: key("Next mark", "bookmark", KeyStroke("⌘↓", keyCode: 125, command: true)), positive: key("Previous mark", "bookmark", KeyStroke("⌘↑", keyCode: 126, command: true)))),
        edges: Edges(left: textSize, right: volume, top: controlTab, bottom: pages), isBuiltIn: true)
    static let iterm = Profile(id: "iterm", name: "iTerm2", mode: .code, bundleIDs: ["com.googlecode.iterm2"],
        centre: Field(horizontal: .pair(negative: key("Previous pane", "rectangle.split.2x1", KeyStroke("⌘[", keyCode: 33, command: true), .step), positive: key("Next pane", "rectangle.split.2x1", KeyStroke("⌘]", keyCode: 30, command: true), .step))),
        edges: Edges(right: volume, top: tabs(KeyStroke("⌘←", keyCode: 123, command: true), KeyStroke("⌘→", keyCode: 124, command: true))), isBuiltIn: true)
    static let ghostty = Profile(id: "ghostty", name: "Ghostty", mode: .code, bundleIDs: ["com.mitchellh.ghostty"],
        centre: Field(horizontal: .pair(negative: key("Previous pane", "rectangle.split.2x1", KeyStroke("⌘[", keyCode: 33, command: true), .step), positive: key("Next pane", "rectangle.split.2x1", KeyStroke("⌘]", keyCode: 30, command: true), .step))),
        edges: Edges(left: textSize, right: volume, top: controlTab, bottom: pages), isBuiltIn: true)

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

    // MARK: Coding agents. Used in T3 Code, and from any app by holding Shift as well.

    static let agents = Profile(id: agentsID, name: "Coding agents", mode: .agents, bundleIDs: ["com.t3tools.t3code"],
        centre: Field(vertical: .pair(negative: Control("New session", symbol: "plus.rectangle.fill", .agent(.startSession), commit: .confirm), positive: Control("Read request", symbol: "hand.raised.fill", .agent(.reviewPermission))),
                      horizontal: .pair(negative: Control("Open changes", symbol: "plus.forwardslash.minus", .agent(.openDiff)), positive: Control("Open session", symbol: "arrow.up.forward.app.fill", .agent(.openSession)))),
        edges: Edges(left: .pair(negative: Control("Previous prompt", symbol: "text.bubble.fill", .agent(.previousPrompt), commit: .step), positive: Control("Next prompt", symbol: "text.bubble.fill", .agent(.nextPrompt), commit: .step)),
                     right: volume, top: .pair(negative: Control("Previous session", symbol: "rectangle.stack.fill", .agent(.previousSession), commit: .step), positive: Control("Next session", symbol: "rectangle.stack.fill", .agent(.nextSession), commit: .step)),
                     bottom: .pair(negative: Control("Previous file", symbol: "doc.text.fill", .agent(.previousFile), commit: .step), positive: Control("Next file", symbol: "doc.text.fill", .agent(.nextFile), commit: .step))),
        click: Control("Next needing you", symbol: "bell.badge.fill", .agent(.nextNeedingAttention)), isBuiltIn: true)
}
