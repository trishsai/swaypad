import SwiftUI

/// Design tokens. The windows are quiet lilac paper, the guide is dark plum glass, and light marks
/// the one live thing. The website uses the same values.
enum Ink {
    static let deep = Color(hex: 0x170426)
    static let base = Color(hex: 0x260A3A)
    static let raised = Color(hex: 0x3E1A5C)
    static let level = Color(hex: 0x7A2F93)
}

enum Stone {
    static let window = Color(light: 0xF4F0FA, dark: 0x1A0826)
    static let raised = Color(light: 0xFCFAFF, dark: 0x271136)
    static let sunken = Color(light: 0xE8E0F3, dark: 0x120419)
    static let line = Color(light: 0xD2C5E3, dark: 0x442A58)
    static let text = Color(light: 0x260435, dark: 0xF6EFFF)
    static let secondary = Color(light: 0x66537C, dark: 0xBCA8D3)
}

/// The light. Used as a fill behind ink, never as text on a window (it would fail contrast).
let lamp = Color(hex: 0xC7ADFA)
let orchid = Color(hex: 0xC169CE)
/// Asks for something: a click before it runs, or a session that waits for an answer.
let coral = Color(hex: 0xFF8A80)
let onInk = Color(hex: 0xF6EFFF)
let onInkQuiet = Color(hex: 0xCBB8E4)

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
