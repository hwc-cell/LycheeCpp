import SwiftUI

struct PreferencesView: View {
    @Bindable var workspace: Workspace

    var body: some View {
        TabView {
            editor.tabItem { Label("编辑器", systemImage: "curlybraces") }
            compiler.tabItem { Label("编译", systemImage: "hammer") }
            terminal.tabItem { Label("终端", systemImage: "terminal") }
        }
        .frame(width: 500, height: 322)
        .padding(14)
    }

    private var editor: some View {
        @Bindable var settings = workspace.preferences
        return Form {
            Section("外观") {
                Picker("主题", selection: $workspace.theme) {
                    ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
                }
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
