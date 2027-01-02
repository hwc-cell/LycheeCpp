import SwiftUI

struct WorkspaceView: View {
    @Bindable var workspace: Workspace
    let openSettings: () -> Void
    let updateTitle: (String) -> Void
    private var motion = InterfaceMotion()
    @Namespace private var panelSelection
    @Namespace private var tabSelection
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @State private var browserWidth: CGFloat = 480
    @State private var chatWidth: CGFloat = 366
    @GestureState private var panelDrag: CGFloat = 0
    @State private var panelHeight: CGFloat = 158
    @GestureState private var resizeOffset: CGFloat = 0
    @State private var welcomeAction: WelcomeView.Action?
    @State private var pendingJump: EditorPosition?

    private var palette: EditorPalette { EditorPalette(theme: workspace.theme, system: colorScheme) }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            GeometryReader { space in
                let compact = space.size.width < (workspace.showsSidebar ? 950 : 780)
                let browsing = workspace.sidePanel == .browser
                let expanded = browsing ? workspace.browserExpanded : workspace.chatExpanded
                let full = workspace.sidePanel != nil && (compact || expanded)
                let limit = max(320, space.size.width - (workspace.showsSidebar ? 620 : 425))
                let baseWidth = min(limit, browsing ? browserWidth : chatWidth)
                let width = min(limit, max(320, baseWidth - panelDrag))
                ZStack(alignment: .trailing) {
                    editingWorkspace
                        .padding(.trailing, workspace.sidePanel != nil && !full ? width + 1 : 0)
                        .opacity(full ? 0 : 1)
                        .allowsHitTesting(!full)
                        .accessibilityHidden(full)
                    if workspace.sidePanel != nil {
                        Group {
                            if browsing {
                                BrowserPanel(workspace: workspace, browser: workspace.browser, palette: palette, compact: compact)
                            } else {
                                ChatPanel(workspace: workspace, chat: workspace.chat, palette: palette, compact: compact) {
                                    workspace.settingsPage = .chat
                                    openSettings()
                                }
                            }
                        }
                            .frame(width: full ? space.size.width : width)
                            .frame(maxHeight: .infinity)
                            .overlay(alignment: .leading) {
                                if !full {
                                    Rectangle().fill(palette.border).frame(width: 1)
                                        .frame(width: 8).contentShape(Rectangle()).offset(x: -4)
                                        .gesture(DragGesture(coordinateSpace: .global)
                                            .updating($panelDrag) { value, state, _ in state = value.translation.width }
                                            .onEnded { value in
                                                let next = min(limit, max(320, baseWidth - value.translation.width))
                                                if browsing { browserWidth = next } else { chatWidth = next }
                                            })
                                }
                            }
                            .transition(full ? .opacity : motion.slide(from: .trailing))
                            .zIndex(1)
                    }
                }
                .clipped()
                .animation(motion.pane, value: workspace.sidePanel)
                .animation(motion.pane, value: expanded)
                .onChange(of: full, initial: true) { _, covered in
                    workspace.editorCovered = covered
                }
                .onChange(of: workspace.sidePanel) { _, visible in
                    if visible == nil, let editor = workspace.activeFile?.editor { editor.window?.makeFirstResponder(editor) }
                }
            }
            statusBar
        }
        .frame(minWidth: 690, minHeight: 435)
        .foregroundStyle(palette.ink)
        .background(palette.shell)
        .onChange(of: workspace.activeFile?.name, initial: true) { _, name in
            updateTitle(name ?? "LycheeCpp")
        }
        .onChange(of: workspace.runner.phase) { _, phase in
            if phase == .failed, workspace.runner.diagnostics.contains(where: { $0.severity == .error }) {
                workspace.bottomPanel = .problems
            }
        }
        .sheet(isPresented: $workspace.showsWelcome, onDismiss: finishWelcome) {
            WelcomeView(workspace: workspace, palette: palette) { action in
                welcomeAction = action
                workspace.showsWelcome = false
            }
            .onAppear { workspace.welcomeAppeared() }
        }
        .sheet(isPresented: $workspace.showsGoToLine, onDismiss: performPendingJump) {
            GoToLineSheet { position in
                pendingJump = position
                workspace.showsGoToLine = false
            }
        }
    }

    private var editingWorkspace: some View {
        HStack(spacing: 0) {
            if workspace.showsSidebar {
                fileList.frame(width: 194)
                    .overlay(alignment: .trailing) { Divider() }
                    .transition(motion.slide(from: .leading))
            }
            GeometryReader { layout in
                let minimum: CGFloat = workspace.runner.showsInput && workspace.bottomPanel == .output ? 146 : 100
                let maximum = max(minimum, layout.size.height - 170)
                let baseHeight = min(maximum, max(minimum, panelHeight))
                let height = min(maximum, max(minimum, baseHeight - resizeOffset))
                VStack(spacing: 0) {
                    if workspace.files.count > 1 && !workspace.showsSidebar {
                        tabs.transition(motion.slide(from: .top))
                    }
                    editorArea
                        .transaction { $0.animation = nil }
                    if workspace.showsConsole {
                        VStack(spacing: 0) {
                            resizeHandle(height: baseHeight, minimum: minimum, maximum: maximum)
                            WorkspacePanel(workspace: workspace, palette: palette)
                                .frame(height: height)
                        }
                        .transition(motion.slide(from: .bottom))
                        .zIndex(1)
                    }
                }
                .background(palette.editor)
                .clipped()
                .animation(motion.pane, value: workspace.files.count)
                .animation(motion.pane, value: workspace.showsConsole)
            }
        }
        .clipped()
        .animation(motion.pane, value: workspace.showsSidebar)
    }

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("已打开的文件")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 10).padding(.top, 13)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(workspace.files) { file in fileButton(file, inSidebar: true) }
                    }
                    .animation(motion.pane, value: workspace.files.count)
                    .animation(motion.feedback, value: workspace.selection)
                    .padding(.bottom, 8)
                }
                .onChange(of: workspace.selection, initial: true) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
        .padding(.horizontal, 8)
        .background(palette.sidebar)
    }

    private var tabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(workspace.files) { file in fileButton(file, inSidebar: false) }
                }
                .animation(motion.pane, value: workspace.files.count)
                .animation(motion.feedback, value: workspace.selection)
            }
            .scrollIndicators(.hidden)
            .onChange(of: workspace.selection, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
        .frame(height: 35)
        .background(palette.shell)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func fileButton(_ file: SourceFile, inSidebar: Bool) -> some View {
        let selected = workspace.selection == file.id
        return HStack(spacing: 2) {
            Button { workspace.selection = file.id } label: {
                HStack(spacing: 7) {
                    Image(systemName: file.isRunnable ? "doc.text" : "doc")
                        .foregroundStyle(selected ? palette.accent : palette.muted)
                        .accessibilityHidden(true)
                    Text(file.name)
                        .lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(selected ? palette.ink : palette.muted)
                }
                .font(.system(size: 12, weight: selected ? .medium : .regular))
                .padding(.leading, inSidebar ? 10 : 15)
                .padding(.trailing, 5)
                .frame(maxWidth: inSidebar ? .infinity : 205, minHeight: inSidebar ? 32 : 35, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(file.url?.path ?? file.name)
            .accessibilityAddTraits(selected ? .isSelected : [])

            ChromeIconButton(file.isEdited ? "关闭 \(file.name)（有未保存修改）" : "关闭 \(file.name)",
                             icon: file.isEdited ? "circle.fill" : "xmark",
                             palette: palette, size: file.isEdited ? 6 : 9) { workspace.close(file) }
                .padding(.trailing, 5)
        }
        .background {
            if inSidebar {
                RoundedRectangle(cornerRadius: 6).fill(selected ? palette.selected : .clear)
            } else {
                (selected ? palette.editor : palette.shell)
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(palette.border).frame(width: 1 / displayScale)
                    }
                    .overlay(alignment: .top) {
                        if selected {
                            Rectangle().fill(palette.accent).frame(height: 2)
                                .matchedGeometryEffect(id: "tab", in: tabSelection)
                        }
                    }
            }
        }
        .id(file.id)
        .transition(.asymmetric(insertion: motion.fileInsertion(inSidebar: inSidebar), removal: .opacity))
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
        HStack(spacing: 8) {
            panelButton(.output, "输出", "text.alignleft")
            panelButton(.problems, "问题", "exclamationmark.circle")
            panelButton(.terminal, "终端", "terminal")
            panelActions
            Spacer(minLength: 0)
            if workspace.runner.isBusy {
                ProgressView().controlSize(.mini).accessibilityHidden(true)
            }
            if workspace.runner.phase != .ready {
                Text(workspace.runner.phase.title)
                    .foregroundStyle(statusColor)
                    .contentTransition(.opacity)
                    .animation(motion.feedback, value: workspace.runner.phase)
            }
            if workspace.activeFile?.isEdited == true {
                Text("未保存").foregroundStyle(palette.muted)
            }
            if workspace.activeFile != nil {
                Button { workspace.showsGoToLine = true } label: {
                    Text("行 \(workspace.line)　列 \(workspace.column)")
                        .monospacedDigit().padding(.horizontal, 4)
                        .frame(height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("转到行，第 \(workspace.line) 行，第 \(workspace.column) 列")
                .help("转到行 ⌘L")
                Text("UTF-8").monospaced()
            }
            Divider().frame(height: 14).padding(.horizontal, 3)
            Menu {
                Picker("主题", selection: $workspace.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Label(theme.title, systemImage: theme.icon).tag(theme)
                    }
                }
            } label: {
                Image(systemName: workspace.theme.icon).font(.system(size: 13))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("主题")
            .help("主题")
            ChromeIconButton("设置 ⌘,", icon: "gearshape", palette: palette, action: openSettings)
        }
        .animation(motion.feedback, value: workspace.bottomPanel)
        .lineLimit(1)
        .foregroundStyle(palette.muted)
        .font(.system(size: 11, weight: .regular))
        .padding(.horizontal, 12).frame(height: 34)
        .background {
            palette.shell.overlay(alignment: .top) { Divider() }
        }
    }

    private func panelButton(_ mode: Workspace.BottomPanel, _ title: String, _ icon: String) -> some View {
        let active = workspace.showsConsole && workspace.bottomPanel == mode
        return Button {
            if workspace.editorCovered { workspace.sidePanel = nil }
            workspace.bottomPanel = mode
            workspace.showsConsole = !active || workspace.editorCovered
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).accessibilityHidden(true)
                Text(title)
                if mode == .problems {
                    let count = workspace.runner.diagnostics.count { $0.severity != .note }
                    if count > 0 { Text(count.formatted()).monospacedDigit().foregroundStyle(palette.error) }
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? palette.accent : palette.muted)
            .fixedSize()
            .padding(.horizontal, 6).frame(height: 34)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                if active {
                    Rectangle().fill(palette.accent).frame(height: 2)
                        .matchedGeometryEffect(id: "panel", in: panelSelection)
                        .transition(.opacity)
                }
            }
        }
        .buttonStyle(.plain)
        .help(active ? "收起\(title)" : "显示\(title)")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder private var panelActions: some View {
        if workspace.showsConsole {
            switch workspace.bottomPanel {
            case .terminal:
                if workspace.terminal.state == .running {
                    ChromeIconButton("结束终端会话", icon: "stop.circle", palette: palette) {
                        workspace.terminal.stop()
                    }
                } else {
                    ChromeIconButton("启动终端会话", icon: "arrow.clockwise", palette: palette) {
                        workspace.startTerminal()
                    }
                }
                ViewThatFits {
                    Text(workspace.terminal.state.title).fixedSize()
                    Color.clear.frame(width: 0)
                }
            case .output:
                ChromeIconButton("清空输出", icon: "trash", palette: palette, size: 12) {
                    workspace.runner.clear()
                }
                .disabled(workspace.runner.output.isEmpty)
            case .problems: EmptyView()
            }
        }
    }

    private var statusColor: Color {
        switch workspace.runner.phase {
        case .success: palette.success
        case .failed: palette.error
        default: palette.accent
        }
    }

    private func resizeHandle(height: CGFloat, minimum: CGFloat, maximum: CGFloat) -> some View {
        Divider()
            .frame(height: 8)
            .background(alignment: .bottom) { palette.panel.frame(height: 4) }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .updating($resizeOffset) { value, offset, _ in offset = value.translation.height }
                .onEnded { value in panelHeight = min(maximum, max(minimum, height - value.translation.height)) })
            .accessibilityLabel("下方面板高度")
            .accessibilityAdjustableAction { direction in
                panelHeight = min(maximum, max(minimum, height + (direction == .increment ? 20 : -20)))
            }
    }

    private func finishWelcome() {
        defer { welcomeAction = nil }
        switch welcomeAction {
        case .sample: workspace.runWelcomeSample()
        case .create: workspace.newFile()
        case .open: workspace.openFiles()
        case nil: break
        }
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
