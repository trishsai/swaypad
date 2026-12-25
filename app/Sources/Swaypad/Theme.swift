import SwiftUI

/// Design tokens. Stone carries the windows, ink carries the instrument, lamp marks the one live thing.
enum Ink {
    static let deep = Color(hex: 0x17153A)
    static let base = Color(hex: 0x211E4E)
    static let raised = Color(hex: 0x322E6B)
    static let level = Color(hex: 0x403B85)
}

enum Stone {
    static let window = Color(light: 0xE9ECEF, dark: 0x1A1B24)
    static let raised = Color(light: 0xF7F8FA, dark: 0x242530)
    static let sunken = Color(light: 0xDDE1E6, dark: 0x13141B)
    static let line = Color(light: 0xC6CCD4, dark: 0x3A3C4B)
    static let text = Color(light: 0x211E4E, dark: 0xECEEF3)
    static let secondary = Color(light: 0x565B73, dark: 0xA6AABD)
}

/// The single accent. Used as a fill behind ink, never as text on stone (it would fail contrast).
let lamp = Color(hex: 0xF4BE6A)
let onInk = Color(hex: 0xF1F2F7)
let onInkQuiet = Color(hex: 0xB9BBD6)

enum Radius {
    static let field: CGFloat = 30
    static let panel: CGFloat = 14
    static let control: CGFloat = 8
}

enum Motion {
    /// Critically damped: things that appear or change because of the system.
    static let settle = Animation.spring(response: 0.32, dampingFraction: 1)
    /// Slight overshoot: only after the finger has thrown something.
    static let release = Animation.spring(response: 0.34, dampingFraction: 0.78)
    static let quick = Animation.easeOut(duration: 0.12)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
    }
}
