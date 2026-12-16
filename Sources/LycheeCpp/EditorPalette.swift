import AppKit
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, paper, mint, dark, midnight, plum

    var id: Self { self }
    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "明亮"
        case .paper: "暖纸"
        case .mint: "薄荷"
        case .dark: "暗黑"
        case .midnight: "深海"
        case .plum: "暮紫"
        }
    }

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .paper: "book"
        case .mint: "leaf"
        case .dark: "moon"
        case .midnight: "water.waves"
        case .plum: "moon.stars"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light, .paper, .mint: NSAppearance(named: .aqua)
        case .dark, .midnight, .plum: NSAppearance(named: .darkAqua)
        }
    }
}

struct EditorPalette: Equatable {
    private let theme: AppTheme
    private let colors: Colors

    init(theme: AppTheme, system: ColorScheme) {
        self.theme = theme == .system ? (system == .dark ? .dark : .light) : theme
        colors = Colors.palette(for: self.theme)
    }

    var shell: Color { color(colors.shell) }
    var sidebar: Color { color(colors.sidebar) }
    var panel: Color { color(colors.panel) }
    var editor: Color { Color(nsColor: editorBackground) }
    var border: Color { color(colors.border) }
    var ink: Color { Color(nsColor: editorText) }
    var muted: Color { Color(nsColor: secondaryText) }
    var accent: Color { Color(nsColor: accentText) }
    var selected: Color { color(colors.selected) }
    var hover: Color { color(colors.hover) }
    var success: Color { color(isDark ? 0x85DABE : 0x087153) }
    var warning: Color { color(isDark ? 0xF5BF7A : 0x885200) }
    var error: Color { color(isDark ? 0xFF9CB1 : 0xB43054) }

    var editorBackground: NSColor { rgb(colors.canvas) }
    var currentLine: NSColor { rgb(colors.line) }
    var editorText: NSColor { rgb(colors.text) }
    var secondaryText: NSColor { rgb(colors.muted) }
    var accentText: NSColor { rgb(colors.accent) }
    var textSelection: NSColor { rgb(colors.selection) }
    var comment: NSColor { rgb(colors.comment) }
    var string: NSColor { rgb(colors.string) }
    var directive: NSColor { rgb(colors.directive) }
    var keyword: NSColor { rgb(colors.keyword) }
    var number: NSColor { rgb(colors.number) }
    var symbol: NSColor { rgb(colors.symbol) }

    private var isDark: Bool { theme == .dark || theme == .midnight || theme == .plum }

    func color(for severity: BuildDiagnostic.Severity) -> Color {
        switch severity {
        case .error: error
        case .warning: warning
        case .note: accent
        }
    }

    private func color(_ hex: UInt32) -> Color { Color(nsColor: rgb(hex)) }

    private func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    private struct Colors: Equatable {
        let shell, sidebar, panel, border, selected, hover: UInt32
        let canvas, line, text, muted, accent, selection: UInt32
        let comment, string, directive, keyword, number, symbol: UInt32

        static func palette(for theme: AppTheme) -> Colors {
            switch theme {
            case .system, .light:
                Colors(shell: 0xF7F8F9, sidebar: 0xF2F4F5, panel: 0xFBFCFC, border: 0xDFE2E5,
                       selected: 0xDDEBE9, hover: 0xE5E9EB, canvas: 0xFFFFFF, line: 0xF2F8F7,
                       text: 0x202731, muted: 0x616A72, accent: 0x086961, selection: 0xCBE9E3,
                       comment: 0x697580, string: 0x9D442B, directive: 0x7141A4,
                       keyword: 0xAD295A, number: 0x81541A, symbol: 0x215B9B)
            case .paper:
                Colors(shell: 0xF4EEDC, sidebar: 0xF1EAD7, panel: 0xFAF5E6, border: 0xDFD4BD,
                       selected: 0xEADAC0, hover: 0xEBE2CF, canvas: 0xFFFBF0, line: 0xF8EFD9,
                       text: 0x3B342D, muted: 0x70604E, accent: 0x90471F, selection: 0xF3D9AD,
                       comment: 0x766F5B, string: 0x326640, directive: 0x76437F,
                       keyword: 0x9E361B, number: 0x85411C, symbol: 0x2A5777)
            case .mint:
                Colors(shell: 0xE5F2EC, sidebar: 0xE3F0E9, panel: 0xEDF7F2, border: 0xCCDED6,
                       selected: 0xCEE7DE, hover: 0xD9EBE5, canvas: 0xF3FCF8, line: 0xE3F5ED,
                       text: 0x183631, muted: 0x45685E, accent: 0x006354, selection: 0xBEE7DC,
                       comment: 0x567468, string: 0x80501C, directive: 0x295E9E,
                       keyword: 0x006650, number: 0xB2385D, symbol: 0x70418B)
            case .dark:
                Colors(shell: 0x23262B, sidebar: 0x202328, panel: 0x1E2126, border: 0x34383E,
                       selected: 0x263F40, hover: 0x32373C, canvas: 0x191C20, line: 0x202E30,
                       text: 0xE0E5EB, muted: 0xA3AAB4, accent: 0x79D4C0, selection: 0x254C4A,
                       comment: 0x939FA8, string: 0xF0AC89, directive: 0xCFA2EE,
                       keyword: 0xF48BAA, number: 0xEDCA84, symbol: 0x91C5F2)
            case .midnight:
                Colors(shell: 0x132438, sidebar: 0x102033, panel: 0x0E1E31, border: 0x253B50,
                       selected: 0x173B55, hover: 0x21394E, canvas: 0x0B1728, line: 0x122941,
                       text: 0xD8EDFF, muted: 0x9BB8D0, accent: 0x67D8FB, selection: 0x20486D,
                       comment: 0x8BA4BB, string: 0x8DE6BD, directive: 0xAEAAFF,
                       keyword: 0x6ACFF6, number: 0xFFBE7E, symbol: 0xFF9FBD)
            case .plum:
                Colors(shell: 0x2B2236, sidebar: 0x281F32, panel: 0x251C2E, border: 0x45354D,
                       selected: 0x4E3154, hover: 0x412F49, canvas: 0x201927, line: 0x33243F,
                       text: 0xF3E7F7, muted: 0xC8AECF, accent: 0xF3A9D6, selection: 0x593460,
                       comment: 0xB19ABA, string: 0xF2C682, directive: 0xA3D9EF,
                       keyword: 0xFA9BC8, number: 0xA9E3CE, symbol: 0xC2ADFF)
            }
        }
    }
}
