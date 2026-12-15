import SwiftUI

struct WorkspacePanel: View {
    @Bindable var workspace: Workspace
    let palette: EditorPalette

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                tab(.output, title: "输出", icon: "text.alignleft")
                tab(.problems, title: "问题", icon: "exclamationmark.circle",
                    count: workspace.runner.diagnostics.count { $0.severity != .note })
                tab(.terminal, title: "终端", icon: "terminal")
                Spacer()
                if workspace.bottomPanel == .terminal {
                    Text(workspace.terminal.state.title)
                        .font(.system(size: 11)).foregroundStyle(palette.muted)
                        .lineLimit(1).truncationMode(.tail)
                    if workspace.terminal.state == .running {
                        ChromeIconButton("结束终端会话", icon: "stop.circle", palette: palette, size: 13) {
                            workspace.terminal.stop()
                        }
                    } else {
                        ChromeIconButton("启动终端会话", icon: "arrow.clockwise", palette: palette, size: 12) {
                            workspace.startTerminal()
                        }
                    }
                }
                if workspace.bottomPanel == .output {
                    ChromeIconButton("清空输出", icon: "trash", palette: palette, size: 12) {
                        workspace.runner.clear()
                    }
                    .disabled(workspace.runner.output.isEmpty)
                }
                ChromeIconButton("隐藏下方面板", icon: "xmark", palette: palette, size: 10) {
                    workspace.showsConsole = false
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 6)

            Rectangle().fill(palette.border).frame(height: 1)
            switch workspace.bottomPanel {
            case .output:
                output
                if workspace.runner.acceptsInput {
                    ProgramInput(runner: workspace.runner)
                }
            case .problems: problems
            case .terminal:
                TerminalPane(session: workspace.terminal, palette: palette, fontSize: workspace.preferences.terminalFontSize)
                    .padding(.leading, 8)
                    .background(palette.editor)
                    .onAppear {
                        DispatchQueue.main.async {
                            guard workspace.showsConsole && workspace.bottomPanel == .terminal else { return }
                            if workspace.terminal.state == .idle { workspace.startTerminal() }
                            else { workspace.terminal.focus() }
                        }
                    }
            }
        }
        .background(palette.panel)
    }

    private func tab(_ mode: Workspace.BottomPanel, title: String, icon: String, count: Int = 0) -> some View {
        let selected = workspace.bottomPanel == mode
        return Button {
            workspace.bottomPanel = mode
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).accessibilityHidden(true)
                Text(title)
                if count > 0 {
                    Text(count.formatted())
                        .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(palette.selected, in: Capsule())
                        .foregroundStyle(palette.accent)
                }
            }
            .font(.system(size: 11, weight: selected ? .semibold : .medium))
            .foregroundStyle(selected ? palette.ink : palette.muted)
            .fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(selected ? palette.hover : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count > 0 ? "\(title)，\(count) 项" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var output: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if workspace.runner.output.isEmpty {
                        Text("运行当前文件后，程序输出会显示在这里。")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.muted)
                    } else {
                        Text(verbatim: workspace.runner.output)
                            .foregroundStyle(palette.ink)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    Color.clear.frame(height: 1).id("console-end")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 13).padding(.vertical, 10)
            }
            .onChange(of: workspace.runner.output) { proxy.scrollTo("console-end", anchor: .bottom) }
        }
    }

    private var problems: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if let fix = workspace.streamFix {
                    HStack(spacing: 10) {
                        Text("\(fix.names) 属于标准库，需要加上 std:: 前缀。")
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("补上 std::") { workspace.applyStreamFix() }
                            .fixedSize()
                    }
                    .font(.system(size: 12))
                    .padding(8)
                }
                if workspace.runner.diagnostics.isEmpty {
                    Text(workspace.runner.phase == .ready ? "编译后可在这里检查错误和警告。" : "没有编译器报告的问题。")
                        .font(.system(size: 12)).foregroundStyle(palette.muted)
                        .padding(.horizontal, 7).padding(.vertical, 6)
                }
                ForEach(workspace.runner.diagnostics) { diagnostic in
                    if workspace.canJump(to: diagnostic) {
                        Button { workspace.jump(to: diagnostic) } label: {
                            problemRow(diagnostic, canJump: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("跳到代码位置")
                    } else {
                        problemRow(diagnostic, canJump: false)
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }

    private func problemRow(_ diagnostic: BuildDiagnostic, canJump: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon(for: diagnostic.severity))
                .foregroundStyle(palette.color(for: diagnostic.severity))
                .frame(width: 16)
                .accessibilityLabel(diagnostic.severity.label)
            Text(verbatim: diagnostic.message)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let location = diagnostic.location {
                Text("\(location.url.lastPathComponent):\(location.position.line):\(location.position.column)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(location.url.path)
            }
            if canJump {
                Image(systemName: "arrow.turn.down.right").foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 7).padding(.vertical, 6)
        .background(palette.editor, in: RoundedRectangle(cornerRadius: 5))
        .contentShape(Rectangle())
    }

    private func icon(for severity: BuildDiagnostic.Severity) -> String {
        switch severity {
        case .error: "xmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .note: "info.circle"
        }
    }
}

private struct ProgramInput: View {
    @Bindable var runner: BuildRunner
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("输入内容，按回车发送", text: $runner.inputLine)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13, design: .monospaced))
                .accessibilityLabel("程序标准输入")
                .focused($focused)
                .onSubmit(send)
            Button("发送", action: send)
                .fixedSize()
                .disabled(runner.sendingInput)
            Button("结束输入") { runner.endInput() }
                .fixedSize()
                .disabled(runner.sendingInput || !runner.inputLine.isEmpty)
                .help("向程序发送文件结束符（EOF）")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .overlay(alignment: .top) { Divider() }
        .task {
            // Keep focus in the editor for programs that exit immediately.
            try? await Task.sleep(for: .milliseconds(120))
            if !Task.isCancelled && runner.acceptsInput { focused = true }
        }
    }

    private func send() {
        runner.sendLine()
        focused = true
    }
}
