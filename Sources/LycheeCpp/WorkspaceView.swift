import SwiftUI

private let chrome = Color(red: 0.12, green: 0.108, blue: 0.17)
private let sidebar = Color(red: 0.143, green: 0.124, blue: 0.20)
private let console = Color(red: 0.073, green: 0.066, blue: 0.112)
private let accent = Color(nsColor: EditorPalette.accent)
private let muted = Color(nsColor: EditorPalette.muted)
private let ink = Color(nsColor: EditorPalette.text)
private let lineColor = Color.white.opacity(0.09)

struct WorkspaceView: View {
    @Bindable var workspace: Workspace
    @State private var editingInput = false
    @State private var consoleHeight: CGFloat = 165
    @GestureState private var resizeOffset: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Rectangle().fill(lineColor).frame(height: 1)
            HStack(spacing: 0) {
                if workspace.showsSidebar {
                    fileList.frame(width: 200)
                    Rectangle().fill(lineColor).frame(width: 1)
                }
                VStack(spacing: 0) {
                    tabs
                    Rectangle().fill(lineColor).frame(height: 1)
                    if workspace.showsConsole {
                        GeometryReader { layout in
                            let maximum = max(95, layout.size.height - 155)
                            let height = min(maximum, max(95, consoleHeight - resizeOffset))
                            VStack(spacing: 0) {
                                editorArea
                                Rectangle().fill(lineColor)
                                    .frame(height: 1)
                                    .frame(height: 6)
                                    .contentShape(Rectangle())
                                    .gesture(DragGesture(minimumDistance: 0)
                                        .updating($resizeOffset) { value, offset, _ in
                                            offset = value.translation.height
                                        }
                                        .onEnded { value in
                                            consoleHeight = min(maximum, max(95, consoleHeight - value.translation.height))
                                        })
                                    .accessibilityLabel("控制台高度")
                                    .accessibilityAdjustableAction { direction in
                                        consoleHeight = min(maximum, max(95, height + (direction == .increment ? 20 : -20)))
                                    }
                                consoleArea.frame(height: height)
                            }
                        }
                    } else {
                        editorArea
                    }
                }
            }
            statusBar
        }
        .frame(minWidth: 690, minHeight: 455)
        .foregroundStyle(ink)
        .background(chrome)
        .preferredColorScheme(.dark)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().scaledToFit().frame(width: 27, height: 27)
                .accessibilityHidden(true)
            Text("LycheeCpp").font(.system(size: 15, weight: .semibold, design: .rounded))
            Spacer()
            tool("显示或隐藏文件栏", icon: "sidebar.left") { workspace.showsSidebar.toggle() }
            tool("显示或隐藏控制台", icon: "rectangle.bottomthird.inset.filled") { workspace.showsConsole.toggle() }
            Rectangle().fill(lineColor).frame(width: 1, height: 20).padding(.horizontal, 3)
            Menu {
                Picker("C++ 标准", selection: $workspace.standard) {
                    Text("C++17").tag("c++17")
                    Text("C++20").tag("c++20")
                    Text("C++23").tag("c++23")
                }
            } label: {
                Text(workspace.standard.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
            }
            .fixedSize()
            .help("选择 C++ 标准")
            Button("编译", systemImage: "hammer") { workspace.build(run: false) }
                .buttonStyle(.bordered)
                .disabled(workspace.activeFile?.isRunnable != true || workspace.runner.isBusy)
                .help("编译 ⌘B")
            if workspace.runner.isBusy {
                Button("停止", systemImage: "stop.fill") { workspace.runner.stop() }
                    .buttonStyle(RunButtonStyle(stopping: true))
            } else {
                Button("运行", systemImage: "play.fill") { workspace.build(run: true) }
                    .buttonStyle(RunButtonStyle(stopping: false))
                    .disabled(workspace.activeFile?.isRunnable != true)
                    .help("编译并运行 ⌘R")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(chrome)
    }

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Text("已打开文件").font(.system(size: 11, weight: .semibold)).foregroundStyle(muted)
                Spacer()
                tool("新建文件", icon: "plus") { workspace.newFile() }
                tool("打开文件", icon: "folder") { workspace.openFiles() }
            }
            .padding(.horizontal, 9)
            ScrollView {
                VStack(spacing: 3) {
                    ForEach(workspace.files) { file in
                        Button { workspace.selection = file.id } label: {
                            HStack(spacing: 8) {
                                Image(systemName: file.isRunnable ? "chevron.left.forwardslash.chevron.right" : "doc.text")
                                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(accent)
                                    .frame(width: 16)
                                Text(file.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Spacer(minLength: 4)
                                if file.isEdited { Circle().fill(accent).frame(width: 5, height: 5) }
                            }
                            .padding(.horizontal, 9).frame(height: 32)
                            .background(workspace.selection == file.id ? accent.opacity(0.15) : .clear,
                                        in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(file.url?.path ?? file.name)
                        .accessibilityAddTraits(workspace.selection == file.id ? .isSelected : [])
                    }
                }
            }
        }
        .padding(10)
        .background(sidebar)
    }

    private var tabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(workspace.files) { file in
                        let selected = workspace.selection == file.id
                        HStack(spacing: 9) {
                            Button { workspace.selection = file.id } label: {
                                Text(file.name)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? ink : muted)
                                    .lineLimit(1)
                                    .padding(.leading, 13)
                                    .frame(height: 34)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            tool(file.isEdited ? "关闭 \(file.name)（有未保存修改）" : "关闭 \(file.name)",
                                 icon: file.isEdited ? "circle.fill" : "xmark", size: 8) { workspace.close(file) }
                                .padding(.trailing, 7)
                        }
                        .background(selected ? Color(nsColor: EditorPalette.canvas) : .clear)
                        .overlay(alignment: .bottom) {
                            if selected {
                                Rectangle().fill(LinearGradient(colors: [.pink, accent, .blue],
                                                                startPoint: .leading, endPoint: .trailing))
                                    .frame(height: 2)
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
        .frame(height: 34)
        .background(chrome)
    }

    private var editorArea: some View {
        ZStack {
            Color(nsColor: EditorPalette.canvas)
            ForEach(workspace.files) { file in
                let active = workspace.selection == file.id
                CodeEditor(file: file, fontSize: workspace.fontSize, isActive: active) { row, column in
                    guard workspace.selection == file.id else { return }
                    workspace.line = row
                    workspace.column = column
                }
                .opacity(active ? 1 : 0)
                .allowsHitTesting(active)
                .accessibilityHidden(!active)
            }
            if workspace.activeFile == nil {
                VStack(spacing: 14) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 26, weight: .medium)).foregroundStyle(accent)
                        .accessibilityHidden(true)
                    Text("打开或新建 C++ 文件").font(.system(size: 15, weight: .medium))
                    HStack {
                        Button("打开文件…") { workspace.openFiles() }
                        Button("新建文件") { workspace.newFile() }
                    }
                }
            }
        }
    }

    private var consoleArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "terminal").foregroundStyle(accent).accessibilityHidden(true)
                Text("控制台").font(.system(size: 11, weight: .semibold))
                Spacer()
                Button {
                    editingInput.toggle()
                } label: {
                    Label(workspace.input.isEmpty ? "程序输入" : "程序输入 · 已设置", systemImage: "keyboard")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .popover(isPresented: $editingInput, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("程序启动时读取的标准输入").font(.headline)
                        TextEditor(text: $workspace.input)
                            .font(.system(size: 13, design: .monospaced))
                            .accessibilityLabel("标准输入")
                            .frame(height: 120)
                        Button("完成") { editingInput = false }
                            .keyboardShortcut(.defaultAction)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(14).frame(width: 320)
                }
                tool("清空输出", icon: "trash", size: 11) { workspace.runner.clear() }
                    .disabled(workspace.runner.output.isEmpty)
            }
            .padding(.horizontal, 14).frame(height: 34)
            .background(chrome)
            Rectangle().fill(lineColor).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if workspace.runner.output.isEmpty {
                            Text("编译诊断和程序输出会显示在这里。")
                                .foregroundStyle(muted)
                        } else {
                            Text(workspace.runner.output)
                                .foregroundStyle(ink)
                                .textSelection(.enabled)
                                .accessibilityLabel(workspace.runner.output)
                        }
                        Color.clear.frame(height: 1).id("console-end")
                    }
                    .font(.system(size: 12, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 15).padding(.vertical, 12)
                }
                .onChange(of: workspace.runner.output) { proxy.scrollTo("console-end", anchor: .bottom) }
            }
        }
        .background(console)
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            if workspace.runner.isBusy {
                ProgressView().controlSize(.mini).accessibilityHidden(true)
            } else {
                Circle().fill(statusColor).frame(width: 5, height: 5).accessibilityHidden(true)
            }
            Text(workspace.runner.phase.title)
            if let file = workspace.activeFile, file.isEdited {
                Text("未保存").foregroundStyle(accent)
            }
            Spacer()
            if workspace.activeFile != nil {
                Text("第 \(workspace.line) 行，第 \(workspace.column) 列")
                    .monospacedDigit()
                Text("UTF-8").padding(.leading, 10)
            }
        }
        .foregroundStyle(muted)
        .font(.system(size: 10, weight: .medium))
        .padding(.horizontal, 15).frame(height: 26)
        .background(chrome)
        .overlay(alignment: .top) { Rectangle().fill(lineColor).frame(height: 1) }
    }

    private var statusColor: Color {
        switch workspace.runner.phase {
        case .success: Color(red: 0.64, green: 0.89, blue: 0.72)
        case .failed: Color(red: 1, green: 0.55, blue: 0.66)
        default: accent
        }
    }

    private func tool(_ label: String, icon: String, size: CGFloat = 13, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 23, height: 23)
                .contentShape(Rectangle())
        }
        .buttonStyle(ToolButtonStyle())
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct ToolButtonStyle: ButtonStyle {
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovered && enabled ? ink : muted)
            .background(Color.white.opacity(configuration.isPressed ? 0.13 : hovered && enabled ? 0.07 : 0),
                        in: RoundedRectangle(cornerRadius: 5))
            .opacity(enabled ? 1 : 0.42)
            .onHover { hovered = $0 }
    }
}

private struct RunButtonStyle: ButtonStyle {
    let stopping: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 13).frame(height: 29)
            .background {
                RoundedRectangle(cornerRadius: 7).fill(
                    LinearGradient(colors: stopping ? [Color(red: 0.66, green: 0.19, blue: 0.42), .pink.opacity(0.75)]
                                   : [Color(red: 0.54, green: 0.29, blue: 0.88), Color(red: 0.25, green: 0.31, blue: 0.83)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            }
            .opacity(enabled ? configuration.isPressed ? 0.78 : 1 : 0.4)
    }
}
