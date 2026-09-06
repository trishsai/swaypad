import AppKit
import Carbon.HIToolbox

/// What the engine watches on the Mac.
@MainActor
public protocol SystemMonitoring: AnyObject {
    var frontApp: FrontApp? { get }
    /// Pointer position in AppKit screen coordinates.
    var pointer: CGPoint { get }
    var isTrusted: Bool { get }
    var onFrontAppChange: (() -> Void)? { get set }
    var onInterrupt: ((CancelReason) -> Void)? { get set }
    func requestTrust()
    func snapshot() -> SystemSnapshot
    /// The text selected in that app, asked of Accessibility. The clipboard is never used.
    func selectedText(in app: FrontApp) -> String?
}

extension SystemMonitoring {
    public func selectedText(in app: FrontApp) -> String? { nil }
}

@MainActor
public final class SystemMonitor: SystemMonitoring {
    public var onFrontAppChange: (() -> Void)?
    public var onInterrupt: ((CancelReason) -> Void)?

    public init() {
        let center = NSWorkspace.shared.notificationCenter
        func on(_ name: Notification.Name, _ run: @escaping @MainActor (SystemMonitor) -> Void) {
            _ = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { run(self) } }
            }
        }
        on(NSWorkspace.didActivateApplicationNotification) { $0.onFrontAppChange?() }
        on(NSWorkspace.willSleepNotification) { $0.onInterrupt?(.sleep) }
        on(NSWorkspace.screensDidSleepNotification) { $0.onInterrupt?(.sleep) }
        on(NSWorkspace.sessionDidResignActiveNotification) { $0.onInterrupt?(.sessionSwitch) }
    }

    public var frontApp: FrontApp? {
        NSWorkspace.shared.frontmostApplication.map { FrontApp(name: $0.localizedName ?? "the front app", bundleID: $0.bundleIdentifier, pid: $0.processIdentifier) }
    }
    public var pointer: CGPoint { NSEvent.mouseLocation }
    public var isTrusted: Bool { AXIsProcessTrusted() }
    public func selectedText(in app: FrontApp) -> String? {
        guard isTrusted, app.pid > 0 else { return nil }
        func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
            // An app that has hung must not hang the guide with it.
            AXUIElementSetMessagingTimeout(element, 0.25)
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
        }
        guard let focused = read(AXUIElementCreateApplication(app.pid), kAXFocusedUIElementAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let field = focused as! AXUIElement
        guard read(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              let text = read(field, kAXSelectedTextAttribute) as? String, !text.isEmpty else { return nil }
        return text
    }
    public func requestTrust() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    public func snapshot() -> SystemSnapshot {
        .read(hasAccessibility: isTrusted, running: Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)))
    }
}

/// ⌃⌥⌘Esc through Carbon: needs no permission and does not depend on the capture layer.
@MainActor
final class EmergencyHotKey {
    private nonisolated static let signature: OSType = 0x53575053 // 'SWPS'
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var action: () -> Void = {}

    func unregister() {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
        key = nil; handler = nil
    }

    /// Returns false when macOS refuses the combination.
    func register(_ action: @escaping () -> Void) -> Bool {
        guard key == nil else { return true }
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            guard let context, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                                 nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == EmergencyHotKey.signature else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { Unmanaged<EmergencyHotKey>.fromOpaque(context).takeUnretainedValue().action() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        return RegisterEventHotKey(UInt32(kVK_Escape), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: Self.signature, id: 1),
                                   GetApplicationEventTarget(), 0, &key) == noErr
    }
}
