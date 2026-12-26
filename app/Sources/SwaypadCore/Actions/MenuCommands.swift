import AppKit
import ApplicationServices

/// One command in an app's menu bar, read live and never stored.
public struct MenuCommand: Identifiable, Hashable, Sendable {
    public var id: [String] { path }
    /// Titles from the menu bar down, such as ["File", "New Tab"].
    public var path: [String]
    public var shortcut: KeyStroke?
    public var isEnabled: Bool
    public init(path: [String], shortcut: KeyStroke? = nil, isEnabled: Bool = true) {
        self.path = path; self.shortcut = shortcut; self.isEnabled = isEnabled
    }
}

/// A menu or menu item. Accessibility supplies the real ones, tests their own.
protocol MenuElement {
    var info: MenuItemInfo { get }
    /// The items of its submenu. Empty for a command.
    var items: [Self] { get }
}

struct MenuItemInfo {
    var title: String
    var isEnabled = true
    var character: String?
    var virtualKey: Int?
    var modifiers = 0
}

enum MenuWalker {
    static let maxDepth = ProfileStore.maxMenuDepth, maxCommands = 1500
    /// Menus that list the user's own pages and profiles. Only what has a shortcut is a command.
    private static let contentMenus: Set<String> = ["history", "bookmarks", "favorites", "favourites", "profiles", "people"]
    /// Menus that end with a list of open windows or tabs.
    private static let listMenus: Set<String> = ["window", "tab"]
    private static let windowCommands: Set<String> = ["bring all to front", "arrange in front"]
    /// Submenus of files, contacts and pages. These names are recognised in English only.
    private static func isContent(_ title: String) -> Bool {
        let t = title.lowercased()
        return t.contains("recent") || ["share", "services", "open with"].contains(t) || contentMenus.contains(t)
    }

    static func plain(_ title: String) -> String {
        title.replacingOccurrences(of: "...", with: "…").trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// Every command under the menu bar's menus, except the Apple menu and the user's own content.
    static func list<E: MenuElement>(_ menus: [E], windowTitles: [String], deadline: Date = .distantFuture) -> [MenuCommand] {
        var found: [MenuCommand] = []
        let windows = Set(windowTitles.filter { !$0.isEmpty }.map(plain))
        func walk(_ items: [E], _ path: [String], onlyWithShortcuts: Bool) {
            for item in items where found.count < maxCommands && Date() < deadline {
                let info = item.info
                if info.title.isEmpty || windows.contains(plain(info.title)) { continue }
                let under = item.items
                if under.isEmpty {
                    let shortcut = shortcut(info)
                    if !onlyWithShortcuts || shortcut != nil {
                        found.append(MenuCommand(path: path + [info.title], shortcut: shortcut, isEnabled: info.isEnabled))
                    }
                } else if !onlyWithShortcuts && !isContent(info.title) && path.count < maxDepth - 1 {
                    walk(under, path + [info.title], onlyWithShortcuts: false)
                }
            }
        }
        for menu in menus.dropFirst() {
            let title = menu.info.title, name = plain(title)
            var items = menu.items
            if listMenus.contains(name), let last = items.lastIndex(where: { $0.info.title.isEmpty }) {
                items = Array(items[..<last]) + items[last...].filter { windowCommands.contains(plain($0.info.title)) }
            }
            walk(items, [title], onlyWithShortcuts: contentMenus.contains(name))
        }
        return found
    }

    enum Found<E> { case item(E), missing, disabled, submenu, appleMenu }

    static func find<E: MenuElement>(_ path: [String], in menus: [E]) -> Found<E> {
        guard let first = path.first, path.count > 1 else { return .missing }
        // The first menu is Apple's: restart, shut down and log out are never chosen by a gesture.
        if let apple = menus.first, plain(apple.info.title) == plain(first) { return .appleMenu }
        var choices = Array(menus.dropFirst()), match: E?
        for title in path {
            guard let next = choices.first(where: { plain($0.info.title) == plain(title) }) else { return .missing }
            match = next
            choices = next.items
        }
        guard let item = match else { return .missing }
        if !choices.isEmpty { return .submenu }
        return item.info.isEnabled ? .item(item) : .disabled
    }

    /// The shortcut a menu shows beside an item, when it can be told exactly.
    static func shortcut(_ info: MenuItemInfo) -> KeyStroke? {
        // AXMenuItemCmdModifiers: 1 shift, 2 option, 4 control, 8 means no command key.
        let m = info.modifiers
        let shift = m & 1 != 0, option = m & 2 != 0, control = m & 4 != 0, command = m & 8 == 0
        let name: String, code: UInt16
        if let c = info.character, c.count == 1, let first = c.first, first.isASCII, !first.isWhitespace, first.asciiValue.map({ $0 > 32 && $0 < 127 }) == true {
            name = c.uppercased()
            code = UInt16(info.virtualKey ?? 0)
        } else if let key = info.virtualKey, key >= 0, key < 128, let special = KeyStroke.names[UInt16(key)] {
            name = special
            code = UInt16(key)
        } else {
            return nil
        }
        let display = (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + name
        return KeyStroke(display, keyCode: code, command: command, shift: shift, option: option, control: control)
    }
}

/// The real menu bar of one app, through Accessibility.
struct AXMenuElement: MenuElement, @unchecked Sendable {
    let element: AXUIElement

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
    private static func children(_ element: AXUIElement) -> [AXUIElement] { value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }

    var info: MenuItemInfo {
        let names = [kAXTitleAttribute, kAXEnabledAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdVirtualKeyAttribute,
                     kAXMenuItemCmdModifiersAttribute] as CFArray
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, names, [], &values) == .success, let v = values as? [Any], v.count == 5 else {
            return MenuItemInfo(title: "")
        }
        return MenuItemInfo(title: v[0] as? String ?? "", isEnabled: v[1] as? Bool ?? true, character: v[2] as? String,
                            virtualKey: v[3] as? Int, modifiers: v[4] as? Int ?? 0)
    }

    /// An item's submenu sits inside an AXMenu of its own.
    var items: [AXMenuElement] {
        var under = Self.children(element)
        if under.count == 1, Self.value(under[0], kAXRoleAttribute) as? String == kAXMenuRole { under = Self.children(under[0]) }
        return under.map(AXMenuElement.init)
    }

    /// The menu bar of that process, or nothing.
    static func menus(of pid: pid_t) -> [AXMenuElement] {
        let app = AXUIElementCreateApplication(pid)
        // Set on the app's element, this limits every call made through it.
        AXUIElementSetMessagingTimeout(app, 0.5)
        guard let bar = value(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
        return children(bar as! AXUIElement).map(AXMenuElement.init)
    }

    static func windowTitles(of pid: pid_t) -> [String] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        return (value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).compactMap { value($0, kAXTitleAttribute) as? String }
    }

    enum Press { case done, noAnswer, failed }

    func press() -> Press {
        switch AXUIElementPerformAction(element, kAXPressAction as CFString) {
        case .success: .done
        // An app opening a dialog may not reply until it closes.
        case .cannotComplete: .noAnswer
        default: .failed
        }
    }
}

enum Menus {
    private static func background<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { done in DispatchQueue.global(qos: .userInitiated).async { done.resume(returning: work()) } }
    }

    static func commands(of pid: pid_t) async -> [MenuCommand] {
        await background { MenuWalker.list(AXMenuElement.menus(of: pid), windowTitles: AXMenuElement.windowTitles(of: pid), deadline: Date() + 3) }
    }

    /// nil when the command is there and can be chosen.
    private static func refusal<E>(_ found: MenuWalker.Found<E>, _ app: String, _ label: String) -> String? {
        switch found {
        case .item: nil
        case .missing: "\(app)’s menus don’t have the \(label) command right now."
        case .disabled: "\(app)’s \(label) command is switched off right now."
        case .submenu: "\(label) names a submenu in \(app), not a command. Choose one inside it."
        case .appleMenu: "Swaypad never chooses anything in the Apple menu."
        }
    }

    static func problem(_ path: [String], app: FrontApp, label: String) async -> String? {
        await background { refusal(MenuWalker.find(path, in: AXMenuElement.menus(of: app.pid)), app.name, label) }
    }

    static func choose(_ path: [String], app: FrontApp, label: String) async -> ActionResult {
        await background {
            let found = MenuWalker.find(path, in: AXMenuElement.menus(of: app.pid))
            guard case .item(let item) = found else { return .failed(refusal(found, app.name, label) ?? "") }
            // Asked again at the last moment, so it is never chosen in an app that has gone behind.
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid else {
                return .failed("\(app.name) is no longer in front, so nothing was chosen.")
            }
            return switch item.press() {
            case .done: .ok("Chose the menu command in \(app.name).")
            case .noAnswer: .ok("Asked \(app.name) for the menu command. It hasn’t answered yet.")
            case .failed: .failed("\(app.name) would not run that menu command.")
            }
        }
    }
}

extension KeyStroke {
    static let names: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 71: "Clear", 76: "⌤", 114: "Help",
        115: "Home", 116: "Page Up", 117: "⌦", 119: "End", 121: "Page Down", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20"]

    /// The shortcut just pressed, for a recorder. `keyCode` is the key's place on the keyboard, and
    /// the name is what that key types on the current layout. nil for anything but a key press.
    public init?(event: NSEvent) {
        guard event.type == .keyDown else { return nil }
        let f = event.modifierFlags
        // Some layouts type Latin letters only while ⌘ is down.
        let typed = event.characters(byApplyingModifiers: f.contains(.command) ? .command : []) ?? event.charactersIgnoringModifiers ?? ""
        let name = Self.names[event.keyCode] ?? typed.uppercased()
        guard !name.isEmpty else { return nil }
        let display = (f.contains(.control) ? "⌃" : "") + (f.contains(.option) ? "⌥" : "") + (f.contains(.shift) ? "⇧" : "") + (f.contains(.command) ? "⌘" : "") + name
        self.init(display, keyCode: event.keyCode, command: f.contains(.command), shift: f.contains(.shift),
                  option: f.contains(.option), control: f.contains(.control))
    }
}
