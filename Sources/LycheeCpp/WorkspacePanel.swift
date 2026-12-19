import SwiftUI

struct WorkspacePanel: View {
    @Bindable var workspace: Workspace
    let palette: EditorPalette
    private var motion = InterfaceMotion()

    var body: some View {
        VStack(spacing: 0) {
            switch workspace.bottomPanel {
            case .output:
                output
                if workspace.runner.showsInput {
                    ProgramInput(runner: workspace.runner)
                        .transition(motion.detail)
                }
            case .problems: problems
            case .terminal:
                TerminalPane(session: workspace.terminal, palette: palette, fontSize: workspace.preferences.terminalFontSize)
                    .padding(.leading, 12).padding(.top, 6)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.panel)
        .animation(motion.feedback, value: workspace.runner.showsInput)
        .animation(motion.feedback, value: workspace.bottomPanel)
    }

    private var output: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if workspace.runner.output.isEmpty {
                        Text("按 ⌘R 运行当前文件")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.muted)
                    } else {
                        Text(verbatim: workspace.runner.output)
                            .foregroundStyle(palette.ink)
                            .font(.system(size: 12, design: .monospaced))
                            .lineSpacing(2)
                            .textSelection(.enabled)
                    }
                    Color.clear.frame(height: 1).id("console-end")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 12)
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
        .onAppear { focused = true }
    }

    private func send() {
        runner.sendLine()
        focused = true
    }
}
