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

    var shell: Color { color(0xF1F2F7, 0x191B26) }
    var sidebar: Color { color(0xF6F6FA, 0x1D202C) }
    var panel: Color { color(0xFAFAFD, 0x1B1E29) }
    var editor: Color { Color(nsColor: editorBackground) }
    var border: Color { color(0xDCDFE9, 0x303444) }
    var ink: Color { Color(nsColor: editorText) }
    var muted: Color { Color(nsColor: secondaryText) }
    var accent: Color { Color(nsColor: accentText) }
    var selected: Color { color(0xECE6FC, 0x322A4A) }
    var hover: Color { color(0xE6E7F0, 0x2B2E3D) }
    var success: Color { color(0x087153, 0x85DABE) }
    var warning: Color { color(0x885200, 0xF5BF7A) }
    var error: Color { color(0xB43054, 0xFF9CB1) }

    var editorBackground: NSColor { rgb(0xFFFFFF, 0x151722) }
    var editorText: NSColor { rgb(0x23253A, 0xEBEDF8) }
    var secondaryText: NSColor { rgb(0x5F657B, 0xA5ABC2) }
    var accentText: NSColor { rgb(0x5437B9, 0xC7B2FF) }
    var textSelection: NSColor { rgb(0xDBD0FA, 0x443864) }
    var comment: NSColor { rgb(0x677287, 0x9DA7C0) }
    var string: NSColor { rgb(0x0D7456, 0x9CE0B8) }
    var directive: NSColor { rgb(0xAC3764, 0xFFABC3) }
    var keyword: NSColor { rgb(0x6339BA, 0xC7B2FF) }
    var number: NSColor { rgb(0x97521A, 0xF8C686) }
    var symbol: NSColor { rgb(0x275AAB, 0x9FCAFF) }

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
