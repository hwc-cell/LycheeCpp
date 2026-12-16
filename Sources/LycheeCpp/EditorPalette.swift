import AppKit
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }
    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "明亮"
        case .dark: "暗黑"
        }
    }

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

struct EditorPalette: Equatable {
    let isDark: Bool

    init(theme: AppTheme, system: ColorScheme) {
        isDark = theme == .dark || (theme == .system && system == .dark)
    }

    var shell: Color { color(0xF7F8F9, 0x23262B) }
    var sidebar: Color { color(0xF2F4F5, 0x202328) }
    var panel: Color { color(0xFBFCFC, 0x1E2126) }
    var editor: Color { Color(nsColor: editorBackground) }
    var border: Color { color(0xDFE2E5, 0x34383E) }
    var ink: Color { Color(nsColor: editorText) }
    var muted: Color { Color(nsColor: secondaryText) }
    var accent: Color { Color(nsColor: accentText) }
    var selected: Color { color(0xDDEBE9, 0x263F40) }
    var hover: Color { color(0xE5E9EB, 0x32373C) }
    var success: Color { color(0x087153, 0x85DABE) }
    var warning: Color { color(0x885200, 0xF5BF7A) }
    var error: Color { color(0xB43054, 0xFF9CB1) }

    var editorBackground: NSColor { rgb(0xFFFFFF, 0x191C20) }
    var currentLine: NSColor { rgb(0xF2F8F7, 0x202E30) }
    var editorText: NSColor { rgb(0x202731, 0xE0E5EB) }
    var secondaryText: NSColor { rgb(0x616A72, 0xA3AAB4) }
    var accentText: NSColor { rgb(0x086961, 0x79D4C0) }
    var textSelection: NSColor { rgb(0xCBE9E3, 0x254C4A) }
    var comment: NSColor { rgb(0x697580, 0x939FA8) }
    var string: NSColor { rgb(0x9D442B, 0xF0AC89) }
    var directive: NSColor { rgb(0x7141A4, 0xCFA2EE) }
    var keyword: NSColor { rgb(0xAD295A, 0xF48BAA) }
    var number: NSColor { rgb(0x81541A, 0xEDCA84) }
    var symbol: NSColor { rgb(0x215B9B, 0x91C5F2) }

    func color(for severity: BuildDiagnostic.Severity) -> Color {
        switch severity {
        case .error: error
        case .warning: warning
        case .note: accent
        }
    }

    private func color(_ light: UInt32, _ dark: UInt32) -> Color { Color(nsColor: rgb(light, dark)) }

    private func rgb(_ light: UInt32, _ dark: UInt32) -> NSColor {
        let hex = isDark ? dark : light
        return NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                       green: CGFloat((hex >> 8) & 255) / 255,
                       blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}
