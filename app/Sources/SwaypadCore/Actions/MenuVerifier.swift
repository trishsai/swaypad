import ApplicationServices
import Foundation

/// Looks a shortcut up in the front app's menu bar, so a switched-off command is not pressed blind.
public enum MenuVerifier {
    public enum Result: Equatable, Sendable { case enabled, disabled, notFound, unknown }

    /// The menu attributes of one item.
    struct Item { var character: String?; var virtualKey: Int?; var modifiers: Int; var enabled: Bool }

    static func matches(_ item: Item, _ stroke: KeyStroke, keyCode: UInt16) -> Bool {
        // AXMenuItemCmdModifiers: 1 shift, 2 option, 4 control, 8 means no command key.
        let wanted = (stroke.shift ? 1 : 0) | (stroke.option ? 2 : 0) | (stroke.control ? 4 : 0) | (stroke.command ? 0 : 8)
        guard item.modifiers & 15 == wanted else {
            // "⌘+" is often declared as the + character with no Shift.
            return stroke.display.hasSuffix("+") && item.character == "+" && item.modifiers & 15 == wanted & ~1
        }
        if let wantedChar = KeystrokeSender.character(of: stroke), let c = item.character, !c.isEmpty {
            return c.lowercased() == wantedChar
        }
        // Arrows, Tab, Page keys and F-keys have no character.
        return KeystrokeSender.character(of: stroke) == nil && item.virtualKey == Int(keyCode)
    }

    /// Runs off the main thread and gives up after `limit` seconds, so a hung app cannot stall a gesture.
    public static func find(_ stroke: KeyStroke, keyCode: UInt16, pid: pid_t, limit: TimeInterval = 0.25) async -> Result {
        guard AXIsProcessTrusted() else { return .unknown }
        return await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(returning: search(stroke, keyCode: keyCode, pid: pid, deadline: Date() + limit))
            }
        }
    }

    private static func search(_ stroke: KeyStroke, keyCode: UInt16, pid: pid_t, deadline: Date) -> Result {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &bar) == .success, let bar,
              CFGetTypeID(bar) == AXUIElementGetTypeID() else { return .unknown }
        let names = [kAXChildrenAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdVirtualKeyAttribute,
                     kAXMenuItemCmdModifiersAttribute, kAXEnabledAttribute] as CFArray
        var queue = [bar as! AXUIElement], next = 0, sawDisabled = false
        while next < queue.count {
            guard Date() < deadline else { return .unknown }
            let element = queue[next]; next += 1
            var values: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, names, [], &values) == .success,
                  let v = values as? [Any], v.count == 5 else { return .unknown }
            queue += (v[0] as? [AXUIElement]) ?? []
            let item = Item(character: v[1] as? String, virtualKey: v[2] as? Int, modifiers: v[3] as? Int ?? 0, enabled: v[4] as? Bool ?? true)
            guard item.character?.isEmpty == false || item.virtualKey != nil else { continue }
            if matches(item, stroke, keyCode: keyCode) {
                if item.enabled { return .enabled }
                sawDisabled = true
            }
        }
        return sawDisabled ? .disabled : .notFound
    }
}
