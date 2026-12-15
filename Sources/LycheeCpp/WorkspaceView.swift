import SwiftUI

struct WorkspaceView: View {
    @Bindable var workspace: Workspace
    @Environment(\.colorScheme) private var colorScheme
    @State private var panelHeight: CGFloat = 172
    @GestureState private var resizeOffset: CGFloat = 0
    @State private var pendingJump: EditorPosition?

    private var palette: EditorPalette { EditorPalette(theme: workspace.theme, system: colorScheme) }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(palette.border).frame(height: 1)
            HStack(spacing: 0) {
                if workspace.showsSidebar {
                    fileList.frame(width: 196)
                }
                GeometryReader { layout in
                    let minimum: CGFloat = workspace.runner.acceptsInput && workspace.bottomPanel == .output ? 146 : 100
                    let maximum = max(minimum, layout.size.height - 170)
                    let baseHeight = min(maximum, max(minimum, panelHeight))
                    let height = min(maximum, max(minimum, baseHeight - resizeOffset))
                    VStack(spacing: 0) {
                        editorCard
                        if workspace.showsConsole {
                            resizeHandle(height: baseHeight, minimum: minimum, maximum: maximum)
                            WorkspacePanel(workspace: workspace, palette: palette)
                                .frame(height: height)
                                .clipShape(.rect(cornerRadius: 9))
                                .overlay { cardBorder }
                        }
                    }
                    .padding(.vertical, 9)
                    .padding(.leading, workspace.showsSidebar ? 2 : 9)
                    .padding(.trailing, 9)
                }
            }
            statusBar
        }
        .frame(minWidth: 690, minHeight: 435)
        .foregroundStyle(palette.ink)
        .background(palette.shell)
        .onChange(of: workspace.runner.phase) { _, phase in
            if phase == .failed, workspace.runner.diagnostics.contains(where: { $0.severity == .error }) {
                workspace.bottomPanel = .problems
            }
        }
        .sheet(isPresented: $workspace.showsGoToLine, onDismiss: performPendingJump) {
            GoToLineSheet { position in
                pendingJump = position
                workspace.showsGoToLine = false
            }
        }
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 9).strokeBorder(palette.border).allowsHitTesting(false)
    }

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("文件")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.muted)
                Spacer(minLength: 0)
                ChromeIconButton("新建文件", icon: "plus", palette: palette) { workspace.newFile() }
                ChromeIconButton("打开文件", icon: "folder", palette: palette) { workspace.openFiles() }
            }
            .padding(.leading, 9).padding(.trailing, 3)

            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(workspace.files) { file in
                        let selected = workspace.selection == file.id
                        Button { workspace.selection = file.id } label: {
                            HStack(spacing: 8) {
                                fileIcon(file)
                                Text(file.name).font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if file.isEdited { editedDot }
                            }
                            .foregroundStyle(selected ? palette.accent : palette.ink)
                            .padding(.horizontal, 10).padding(.vertical, 7).frame(minHeight: 32)
                            .background(selected ? palette.selected : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(file.url?.path ?? file.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .padding(8)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(palette.sidebar, in: RoundedRectangle(cornerRadius: 9))
        .padding(.vertical, 9)
        .padding(.horizontal, 9)
    }

    private var editorCard: some View {
        VStack(spacing: 0) {
            tabs
            Rectangle().fill(palette.border).frame(height: 1)
            editorArea
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(.rect(cornerRadius: 9))
        .overlay { cardBorder }
    }

    private var tabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(workspace.files) { file in
                        let selected = workspace.selection == file.id
                        HStack(spacing: 1) {
                            Button { workspace.selection = file.id } label: {
                                HStack(spacing: 6) {
                                    fileIcon(file)
                                    Text(file.name).lineLimit(1)
                                }
                                .foregroundStyle(selected ? palette.ink : palette.muted)
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .padding(.leading, 11).padding(.trailing, 5)
                                .padding(.vertical, 6).frame(minHeight: 29)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])

                            ChromeIconButton(file.isEdited ? "关闭 \(file.name)（有未保存修改）" : "关闭 \(file.name)",
                                             icon: file.isEdited ? "circle.fill" : "xmark",
                                             palette: palette, size: file.isEdited ? 6 : 8) { workspace.close(file) }
                                .padding(.trailing, 5)
                        }
                        .background(selected ? palette.editor : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .overlay {
                            if selected {
                                RoundedRectangle(cornerRadius: 6).strokeBorder(palette.border).allowsHitTesting(false)
                            }
                        }
                        .id(file.id)
                    }
                }
                .padding(.horizontal, 7)
            }
            .scrollIndicators(.hidden)
            .onChange(of: workspace.selection) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
        .frame(height: 42)
        .background(palette.panel)
    }

    private var editorArea: some View {
        ZStack {
            palette.editor
            ForEach(workspace.files) { file in
                let active = workspace.selection == file.id
                CodeEditor(
                    file: file, fontSize: CGFloat(workspace.preferences.fontSize),
                    indentWidth: workspace.preferences.indentWidth, lineNumbers: workspace.preferences.lineNumbers,
                    automaticCompletion: workspace.preferences.automaticCompletion, isActive: active,
                    palette: palette, navigation: workspace.navigation.flatMap { $0.fileID == file.id ? $0 : nil }
                ) { row, column in
                    guard workspace.selection == file.id else { return }
                    workspace.line = row
                    workspace.column = column
                }
                .opacity(active ? 1 : 0)
                .allowsHitTesting(active)
                .accessibilityHidden(!active)
            }
            if workspace.activeFile == nil {
                VStack(spacing: 13) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                    Text("打开或新建 C++ 文件").font(.system(size: 15, weight: .semibold))
                    HStack {
                        Button("打开文件…") { workspace.openFiles() }
                        Button("新建文件") { workspace.newFile() }
                    }
                }
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 7) {
            if workspace.runner.isBusy {
                ProgressView().controlSize(.mini).accessibilityHidden(true)
            } else {
                Circle().fill(statusColor).frame(width: 6, height: 6).accessibilityHidden(true)
            }
            Text(workspace.runner.phase.title)
            if workspace.activeFile?.isEdited == true {
                Text("未保存").foregroundStyle(palette.accent).padding(.leading, 4)
            }
            Spacer()
            if workspace.activeFile != nil {
                Button {
                    workspace.showsGoToLine = true
                } label: {
                    Text("第 \(workspace.line) 行，第 \(workspace.column) 列")
                        .monospacedDigit()
                        .padding(.horizontal, 4)
                        .frame(height: 23)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("转到行，第 \(workspace.line) 行，第 \(workspace.column) 列")
                .help("转到行 ⌘L")
                Text("UTF-8").monospaced().padding(.leading, 8)
            }
        }
        .foregroundStyle(palette.muted)
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 14).frame(height: 26)
        .overlay(alignment: .top) { Rectangle().fill(palette.border).frame(height: 1) }
    }

    private var statusColor: Color {
        switch workspace.runner.phase {
        case .success: palette.success
        case .failed: palette.error
        default: palette.accent
        }
    }

    private func resizeHandle(height: CGFloat, minimum: CGFloat, maximum: CGFloat) -> some View {
        Capsule().fill(palette.border)
            .frame(width: 25, height: 2)
            .frame(maxWidth: .infinity)
            .frame(height: 9)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($resizeOffset) { value, offset, _ in offset = value.translation.height }
                .onEnded { value in panelHeight = min(maximum, max(minimum, height - value.translation.height)) })
            .accessibilityLabel("下方面板高度")
            .accessibilityAdjustableAction { direction in
                panelHeight = min(maximum, max(minimum, height + (direction == .increment ? 20 : -20)))
            }
    }

    private func fileIcon(_ file: SourceFile) -> some View {
        Image(systemName: file.isRunnable ? "chevron.left.forwardslash.chevron.right" : "doc.text")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.accent)
            .frame(width: 15)
            .accessibilityHidden(true)
    }

    private var editedDot: some View {
        Circle().fill(palette.accent).frame(width: 5, height: 5).accessibilityLabel("有未保存修改")
    }

    private func performPendingJump() {
        if let position = pendingJump, let file = workspace.activeFile { workspace.jump(to: position, in: file) }
        pendingJump = nil
    }
}

private struct GoToLineSheet: View {
    let submit: (EditorPosition) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var location = ""
    private var position: EditorPosition? { EditorPosition(location: location) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("转到行").font(.headline)
            TextField("行号或 行:列", text: $location)
                .font(.system(size: 13, design: .monospaced))
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .accessibilityLabel("行号或行列")
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("跳转") { if let position { submit(position) } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(position == nil)
            }
        }
        .padding(17).frame(width: 300)
        .onAppear { focused = true }
    }
}
