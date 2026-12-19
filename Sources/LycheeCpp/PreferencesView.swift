import SwiftUI

enum SettingsPage: Hashable { case appearance, editor, compiler, chat, terminal }

struct PreferencesView: View {
    @Bindable var workspace: Workspace

    var body: some View {
        TabView(selection: $workspace.settingsPage) {
            AppearanceSettings(workspace: workspace).tabItem { Label("外观", systemImage: "paintpalette") }.tag(SettingsPage.appearance)
            editor.tabItem { Label("编辑器", systemImage: "curlybraces") }.tag(SettingsPage.editor)
            compiler.tabItem { Label("编译", systemImage: "hammer") }.tag(SettingsPage.compiler)
            ChatPreferences(chat: workspace.chat).tabItem { Label("AI 对话", systemImage: "bubble.left.and.bubble.right") }.tag(SettingsPage.chat)
            terminal.tabItem { Label("终端", systemImage: "terminal") }.tag(SettingsPage.terminal)
        }
        .frame(width: 522, height: 430)
        .padding(14)
    }

    private var editor: some View {
        @Bindable var settings = workspace.preferences
        return Form {
            Section("显示") {
                Stepper("字体大小 \(settings.fontSize) 磅", value: $settings.fontSize, in: 9...30)
                Toggle("显示行号", isOn: $settings.lineNumbers)
            }
            Section("输入") {
                Picker("缩进宽度", selection: $settings.indentWidth) {
                    ForEach([2, 4, 8], id: \.self) { Text("\($0) 个空格").tag($0) }
                }
                Toggle("输入时显示补全建议", isOn: $settings.automaticCompletion)
                Text("补全使用内置的 C++ 统计模型和当前文件。也可以按 ⌥Esc 手动唤出。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var compiler: some View {
        @Bindable var settings = workspace.preferences
        return Form {
            Section("Clang") {
                Picker("语言标准", selection: $workspace.standard) {
                    ForEach(["c++17", "c++20", "c++23"], id: \.self) { Text($0.uppercased()).tag($0) }
                }
                Picker("优化", selection: $settings.optimization) {
                    ForEach(BuildOptions.Optimization.allCases) { Text($0.title).tag($0) }
                }
                Toggle("显示更多警告（-Wall -Wextra）", isOn: $settings.extraWarnings)
                Toggle("将警告视为错误（-Werror）", isOn: $settings.warningsAsErrors)
            }
        }
        .formStyle(.grouped)
    }

    private var terminal: some View {
        @Bindable var settings = workspace.preferences
        return Form {
            Section("新会话") {
                Picker("Shell", selection: $settings.shell) {
                    ForEach(Preferences.Shell.allCases) { Text($0.title).tag($0) }
                }
                Picker("起始目录", selection: $settings.terminalDirectory) {
                    ForEach(Preferences.TerminalDirectory.allCases) { Text($0.title).tag($0) }
                }
                Text("Shell 和起始目录会在下次启动终端时生效。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("外观") {
                Stepper("字体大小 \(settings.terminalFontSize) 磅", value: $settings.terminalFontSize, in: 9...24)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AppearanceSettings: View {
    @Bindable var workspace: Workspace
    @Environment(\.colorScheme) private var system
    private var motion = InterfaceMotion()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("编辑器主题").font(.headline)
                Spacer()
                Toggle("跟随系统", isOn: Binding(
                    get: { workspace.theme == .system },
                    set: { workspace.theme = $0 ? .system : (system == .dark ? .dark : .light) }
                )).toggleStyle(.switch).controlSize(.small)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(AppTheme.allCases.filter { $0 != .system }) { theme in
                    themeButton(theme)
                }
            }
            .animation(motion.feedback, value: workspace.theme)
            Divider()
            Text("Dock 图标").font(.headline)
            HStack(spacing: 8) {
                ForEach(DockIcon.allCases) { icon in
                    let selected = workspace.dockIcon == icon
                    Button {
                        workspace.dockIcon = icon
                    } label: {
                        VStack(spacing: 4) {
                            if let image = icon.image {
                                Image(nsImage: image).resizable().scaledToFit().frame(width: 60, height: 60)
                            }
                            optionName(icon.title, selected: selected)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .animation(motion.feedback, value: workspace.dockIcon)
        }
        .padding(.horizontal, 20)
        .frame(maxHeight: .infinity, alignment: .center)
    }

    private func themeButton(_ theme: AppTheme) -> some View {
        let colors = EditorPalette(theme: theme, system: system)
        let selected = theme == workspace.theme
        return Button {
            workspace.theme = theme
        } label: {
            VStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("int ").foregroundColor(Color(nsColor: colors.keyword)) + Text("main() {")
                    Text("  return ").foregroundColor(Color(nsColor: colors.keyword))
                        + Text("0").foregroundColor(Color(nsColor: colors.number)) + Text(";")
                    Text("}")
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(colors.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8).padding(.horizontal, 12)
                .background(colors.editor, in: .rect(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selected ? 2 : 1)
                }
                .accessibilityHidden(true)
                optionName(theme.title, selected: selected)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func optionName(_ name: String, selected: Bool) -> some View {
        HStack(spacing: 4) {
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
                    .transition(motion.detail)
            }
            Text(name)
        }.font(.system(size: 12, weight: selected ? .semibold : .regular))
    }
}
