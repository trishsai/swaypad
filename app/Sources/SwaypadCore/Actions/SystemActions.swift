import AppKit

/// The real Mac: every non-agent action a profile can name.
@MainActor
public final class SystemActions: ActionPerforming {
    public let windows = WindowPlacer()
    private let runner: CommandRunning
    private let paths: EnginePaths
    private let pasteboard: NSPasteboard
    private let typer: TextTyper
    /// Where an app is, and how it is opened. Replaced in tests.
    var locateApp: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    var launch: (URL) async throws -> Void = { _ = try await NSWorkspace.shared.openApplication(at: $0, configuration: .init()) }
    private static let shortcutsTool = URL(fileURLWithPath: "/usr/bin/shortcuts")

    public init(paths: EnginePaths, runner: CommandRunning = ProcessRunner(), pasteboard: NSPasteboard = .general) {
        self.paths = paths; self.runner = runner; self.pasteboard = pasteboard
        typer = TextTyper()
    }

    init(paths: EnginePaths, typer: TextTyper, runner: CommandRunning = ProcessRunner(), pasteboard: NSPasteboard) {
        self.paths = paths; self.runner = runner; self.pasteboard = pasteboard
        self.typer = typer
    }

    public func stopTyping() { typer.stop() }

    public func check(_ control: Control, in app: FrontApp) async -> String? {
        switch control.action {
        case .keystroke(let stroke):
            guard AXIsProcessTrusted() else { return KeystrokeSender.needsAccess }
            if await menuState(stroke, app) == .disabled { return Self.disabled(app, control) }
        case .openApp(let bundleID, let name):
            if locateApp(bundleID) == nil { return Self.missing(name) }
        case .text:
            return typer.problem()
        case .media, .window, .sendSelection:
            guard AXIsProcessTrusted() else { return KeystrokeSender.needsAccess }
        case .openURL(let text):
            if case .failure(let problem) = LinkPolicy.url(text) { return problem.message }
        case .menu(let path):
            guard AXIsProcessTrusted() else { return KeystrokeSender.needsAccess }
            return await Menus.problem(path, app: app, label: control.label)
        case .microphone:
            if case .failure(let refusal) = Microphone.state() { return refusal.message }
        default: break
        }
        return nil
    }

    public func perform(_ control: Control, in app: FrontApp) async -> ActionResult {
        switch control.action {
        case .keystroke(let stroke):
            guard !stroke.display.isEmpty else { return .failed("No shortcut is recorded for \(control.label). Record one in Controls.") }
            guard AXIsProcessTrusted() else { return .failed(KeystrokeSender.needsAccess) }
            let state = await menuState(stroke, app)
            if state == .disabled { return .failed(Self.disabled(app, control)) }
            let sent = KeystrokeSender.send(stroke, to: app)
            if state == .notFound, sent.succeeded { return .ok("\(sent.message) \(app.name)’s menus don’t list this shortcut.") }
            return sent
        case .media(let key):
            return HardwareKeys.press(key == .playPause ? .playPause : key == .next ? .next : .previous)
        case .window(let placement): return windows.place(placement, app: app)
        case .screenshot: return await screenshot()
        case .microphone: return Microphone.toggle()
        case .shortcut(let name): return await runShortcut(name, input: nil)
        case .sendSelection(let name): return await sendSelection(name, app: app)
        case .shell(let name, let command, let directory): return await shell(name, command, directory)
        case .openURL(let text):
            switch LinkPolicy.url(text) {
            case .failure(let problem): return .failed(problem.message)
            case .success(let url): return NSWorkspace.shared.open(url) ? .ok("Opened the link.") : .failed("No app on this Mac opens that kind of link.")
            }
        case .menu(let path):
            guard AXIsProcessTrusted() else { return .failed(KeystrokeSender.needsAccess) }
            return await Menus.choose(path, app: app, label: control.label)
        case .openApp(let bundleID, let name): return await openApp(bundleID, name)
        case .text(let snippet): return await typer.type(snippet, to: app)
        case .agent, .sequence: return .failed("This action is handled by Swaypad itself.")
        }
    }

    public func stepBrightness(_ direction: Int) -> ActionResult {
        HardwareKeys.press(direction > 0 ? .brightnessUp : .brightnessDown)
    }

    private func menuState(_ stroke: KeyStroke, _ app: FrontApp) async -> MenuVerifier.Result {
        // Moving or extending the insertion point is not a menu command, and a slide presses these
        // many times over, so the menus are not read for them.
        if (123...126).contains(stroke.keyCode) && !stroke.command && !stroke.control { return .unknown }
        return await MenuVerifier.find(stroke, keyCode: KeystrokeSender.resolve(stroke), pid: app.pid)
    }

    private static func missing(_ name: String) -> String {
        "\(name) isn’t installed on this Mac, or it has moved. Choose the app again in Controls."
    }

    private func openApp(_ bundleID: String, _ name: String) async -> ActionResult {
        guard !bundleID.isEmpty else { return .failed("No app is chosen. Choose one in Controls.") }
        guard let url = locateApp(bundleID) else { return .failed(Self.missing(name)) }
        do {
            try await launch(url)
            return .ok("Opened \(name).")
        } catch { return .failed("\(name) would not open. Open it once from the Applications folder, then try again.") }
    }

    private static func disabled(_ app: FrontApp, _ control: Control) -> String {
        "\(app.name)’s \(control.label) command is switched off right now."
    }

    private func screenshot() async -> ActionResult {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
            return .ok("Opened Screenshot.")
        } catch { return .failed("The Screenshot app would not open. Press ⇧⌘5 instead.") }
    }

    private func runShortcut(_ name: String, input: URL?) async -> ActionResult {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .failed("No shortcut is named. Enter its name from the Shortcuts app in Controls.") }
        guard !name.hasPrefix("-") else { return .failed("A shortcut name starting with a dash can’t be run. Rename it in the Shortcuts app.") }
        var arguments = ["run", name]
        if let input { arguments += ["--input-path", input.path] }
        guard let result = await runner.run(Self.shortcutsTool, arguments, directory: nil, log: nil, timeout: nil) else {
            return .failed("The Shortcuts command line tool is missing on this Mac.")
        }
        return result.status == 0 ? .ok("Ran the shortcut.")
            : .failed("The shortcut did not finish. Check in the Shortcuts app that it exists with exactly that name and runs there.")
    }

    private func shell(_ name: String, _ command: String, _ directory: String?) async -> ActionResult {
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .failed("This saved command is empty. Enter it in Controls.") }
        let folder = directory.map { ($0 as NSString).expandingTildeInPath } ?? NSHomeDirectory()
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder), isFolder.boolValue else {
            return .failed("The command’s folder no longer exists. Choose it again.")
        }
        PrivateFile.makeDirectory(paths.logs)
        let safe = String((name.isEmpty ? "command" : name).map { $0.isLetter || $0.isNumber ? $0 : "-" }.prefix(40))
        let log = paths.logs.appendingPathComponent("\(safe).log")
        guard let result = await runner.run(URL(fileURLWithPath: "/bin/zsh"), ["-lc", command], directory: URL(fileURLWithPath: folder), log: log, timeout: nil) else {
            return .failed("The command could not be started.")
        }
        return result.status == 0 ? .ok("The command finished (exit 0). Output is in \(log.path).")
            : .failed("The command failed (exit \(result.status)). Its output is in \(log.path).")
    }

    /// Copies with the app's own Copy command, hands the text to a shortcut, and puts the clipboard back.
    private func sendSelection(_ name: String, app: FrontApp) async -> ActionResult {
        guard !name.isEmpty else { return .failed("No shortcut is named. Enter its name from the Shortcuts app in Controls.") }
        let saved = PasteboardSnapshot(pasteboard)
        let before = pasteboard.changeCount
        let copy = KeystrokeSender.send(KeyStroke("⌘C", keyCode: 8, command: true), to: app)
        guard copy.succeeded else { return copy }
        for _ in 0..<50 where pasteboard.changeCount == before { try? await Task.sleep(for: .milliseconds(20)) }
        guard pasteboard.changeCount != before else { return .failed("Nothing was copied, so nothing was sent. Select some text first.") }
        let text = pasteboard.string(forType: .string)
        saved.restore(to: pasteboard)
        guard let text, !text.isEmpty else { return .failed("The selection has no text to send.") }
        let file = paths.temporary.appendingPathComponent("selection-\(UUID().uuidString).txt")
        guard PrivateFile.write(Data(text.utf8), to: file) else { return .failed("The selection could not be passed to the shortcut.") }
        defer { try? FileManager.default.removeItem(at: file) }
        return await runShortcut(name, input: file)
    }
}

/// Every item and type on a pasteboard, so it can be put back exactly.
struct PasteboardSnapshot {
    private let items: [[(NSPasteboard.PasteboardType, Data)]]
    init(_ pasteboard: NSPasteboard) {
        items = (pasteboard.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } }
    }
    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.writeObjects(items.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        })
    }
}

/// Which links may be opened. Web pages and app links, never files or remote shells.
public enum LinkPolicy {
    public struct Refusal: Error, Equatable { public var message: String }
    private static let refused: Set<String> = ["file", "javascript", "data", "vbscript", "applescript", "about", "blob",
                                               "ssh", "telnet", "vnc", "smb", "afp", "nfs", "ftp", "x-man-page"]

    public static func url(_ text: String) -> Result<URL, Refusal> {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .failure(Refusal(message: "No link is set. Enter one in Controls.")) }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme.count > 1,
              !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            return .failure(Refusal(message: "That isn’t a complete link. Start it with https:// or the app’s own link prefix."))
        }
        guard !refused.contains(scheme) else { return .failure(Refusal(message: "Swaypad doesn’t open \(scheme) links. Use a web or app link.")) }
        if scheme == "http" || scheme == "https", url.host?.isEmpty != false {
            return .failure(Refusal(message: "That web link has no address in it."))
        }
        return .success(url)
    }
}
