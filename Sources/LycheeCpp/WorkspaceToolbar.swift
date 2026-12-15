import SwiftUI

struct AppWordmark: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().scaledToFit().frame(width: 25, height: 25)
                .accessibilityHidden(true)
            Text("LycheeCpp")
                .font(.system(size: 14, weight: .semibold))
        }
        .fixedSize()
    }
}

struct WorkspaceToolbar: View {
    @Bindable var workspace: Workspace
    let openSettings: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var configurationOpen = false

    private var palette: EditorPalette { EditorPalette(theme: workspace.theme, system: colorScheme) }

    var body: some View {
        HStack(spacing: 8) {
            ChromeIconButton(workspace.showsSidebar ? "隐藏文件栏" : "显示文件栏",
                             icon: "sidebar.left", palette: palette) { workspace.showsSidebar.toggle() }
            ChromeIconButton(workspace.showsConsole ? "隐藏下方面板" : "显示下方面板",
                             icon: "rectangle.bottomthird.inset.filled", palette: palette) {
                workspace.showsConsole.toggle()
            }
            ChromeIconButton("设置", icon: "gearshape", palette: palette, action: openSettings)
            Menu {
                Picker("主题", selection: $workspace.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Label(theme.title, systemImage: theme.icon).tag(theme)
                    }
                }
            } label: {
                Image(systemName: workspace.theme.icon)
                    .font(.system(size: 13, weight: .medium))
                    .accessibilityHidden(true)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("主题")
            .help("主题")

            Rectangle().fill(palette.border).frame(width: 1, height: 18).padding(.horizontal, 3)

            Button {
                configurationOpen.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.3")
                    Text(workspace.standard.uppercased()).monospaced()
                }
            }
            .buttonStyle(.bordered)
            .help("运行配置")
            .accessibilityLabel("运行配置")
            .popover(isPresented: $configurationOpen, arrowEdge: .bottom) {
                RunSettingsView(workspace: workspace) { configurationOpen = false }
            }

            Button { workspace.build(run: false) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "hammer").accessibilityHidden(true)
                    Text("编译")
                }
            }
            .buttonStyle(.bordered)
            .disabled(workspace.activeFile?.isRunnable != true || workspace.runner.isBusy)
            .help("编译 ⌘B")

            Button {
                if workspace.runner.isBusy { workspace.runner.stop() }
                else { workspace.build(run: true) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: workspace.runner.isBusy ? "stop.fill" : "play.fill").accessibilityHidden(true)
                    Text(workspace.runner.isBusy ? "停止" : "运行")
                }
            }
            .buttonStyle(PrimaryRunStyle(stopping: workspace.runner.isBusy))
            .disabled(workspace.activeFile?.isRunnable != true && !workspace.runner.isBusy)
            .help(workspace.runner.isBusy ? "停止 ⌘." : "编译并运行 ⌘R")
        }
        .controlSize(.regular)
        .fixedSize()
    }
}

private struct RunSettingsView: View {
    @Bindable var workspace: Workspace
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var palette: EditorPalette { EditorPalette(theme: workspace.theme, system: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("运行配置").font(.system(size: 16, weight: .semibold))
                Spacer()
                Picker("C++ 标准", selection: $workspace.standard) {
                    Text("C++17").tag("c++17")
                    Text("C++20").tag("c++20")
                    Text("C++23").tag("c++23")
                }
                .labelsHidden()
                .accessibilityLabel("C++ 标准")
                .fixedSize()
            }
            if let file = workspace.activeFile, file.isRunnable {
                RunOptionsView(file: file, palette: palette)
            }
            HStack {
                Spacer()
                Button("完成", action: dismiss)
                    .keyboardShortcut(.defaultAction)
                    .tint(palette.accent)
            }
        }
        .padding(17)
        .frame(width: 370)
    }
}

private struct RunOptionsView: View {
    @Bindable var file: SourceFile
    let palette: EditorPalette

    var body: some View {
        Divider()
        inputField("命令行参数", text: $file.runConfiguration.arguments, height: 58)
        Text("每行一个参数，路径里的空格可以直接输入。")
            .font(.system(size: 11))
            .foregroundStyle(palette.muted)
        inputField("标准输入", text: $file.runConfiguration.standardInput, height: 64)

        VStack(alignment: .leading, spacing: 6) {
            Text("工作目录").font(.system(size: 12, weight: .semibold))
            HStack(spacing: 8) {
                Text(file.runConfiguration.workingDirectory?.path ?? (file.url == nil ? "临时目录" : "源文件所在目录"))
                    .lineLimit(1).truncationMode(.middle)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.muted)
                    .help(file.runConfiguration.workingDirectory?.path ?? "")
                Spacer(minLength: 4)
                if file.runConfiguration.workingDirectory != nil {
                    Button("恢复默认") { file.runConfiguration.workingDirectory = nil }
                }
                Button("选择…", action: chooseDirectory)
            }
        }
    }

    private func inputField(_ title: String, text: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 12, weight: .semibold))
            TextEditor(text: text)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(5)
                .frame(height: height)
                .background(palette.editor, in: RoundedRectangle(cornerRadius: 7))
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(palette.border) }
                .accessibilityLabel(title)
        }
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.title = "选择程序工作目录"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = file.runConfiguration.workingDirectory ?? file.url?.deletingLastPathComponent()
        if panel.runModal() == .OK { file.runConfiguration.workingDirectory = panel.url }
    }
}

struct ChromeIconButton: View {
    let label: String
    let icon: String
    let palette: EditorPalette
    var size: CGFloat
    let action: () -> Void

    init(_ label: String, icon: String, palette: EditorPalette, size: CGFloat = 13, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.palette = palette
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .medium))
                .frame(width: 25, height: 25)
                .contentShape(Rectangle())
        }
        .buttonStyle(ChromeButtonStyle(palette: palette))
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct ChromeButtonStyle: ButtonStyle {
    let palette: EditorPalette
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovered && enabled ? palette.ink : palette.muted)
            .background(hovered || configuration.isPressed ? palette.hover : .clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .opacity(enabled ? 1 : 0.45)
            .onHover { hovered = $0 }
    }
}

private struct PrimaryRunStyle: ButtonStyle {
    let stopping: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background {
                RoundedRectangle(cornerRadius: 7).fill(
                    LinearGradient(
                        colors: stopping ? [Color(red: 0.69, green: 0.20, blue: 0.38), Color(red: 0.55, green: 0.18, blue: 0.38)]
                        : [Color(red: 0.39, green: 0.26, blue: 0.82), Color(red: 0.29, green: 0.30, blue: 0.76)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
            }
            .opacity(enabled ? configuration.isPressed ? 0.83 : 1 : 0.42)
    }
}
