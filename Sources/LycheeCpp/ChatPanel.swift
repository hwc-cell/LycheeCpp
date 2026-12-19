import SwiftUI

struct ChatPanel: View {
    let workspace: Workspace
    @Bindable var chat: ChatStore
    let palette: EditorPalette
    let compact: Bool
    let openSettings: () -> Void
    private var motion = InterfaceMotion()
    @State private var renaming: ChatThread?
    @State private var showRename = false
    @State private var showDelete = false
    @State private var name = ""
    @State private var deleting: ChatThread?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ZStack {
                if chat.showHistory {
                    history.transition(motion.slide(from: .leading))
                } else {
                    ThreadView(workspace: workspace, chat: chat, thread: chat.current, palette: palette,
                               openSettings: openSettings)
                        .id(chat.current.id)
                        .transition(.opacity)
                }
            }
            .clipped()
            .animation(motion.pane, value: chat.showHistory)
            .animation(motion.feedback, value: chat.current.id)
        }
        .background(palette.panel)
        .task(id: chat.client.configuration) { await chat.client.connect() }
        .alert("重命名对话", isPresented: $showRename) {
            TextField("对话标题", text: $name)
            Button("取消", role: .cancel) {}
            Button("保存") { renaming?.rename(name) }
        }
        .alert("删除这段对话？", isPresented: $showDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { if let deleting { chat.delete(deleting) } }
        } message: { Text("这段对话的本地记录和草稿会一并删除。") }
        .alert("AI 对话", isPresented: Binding(get: { chat.alert != nil }, set: { if !$0 { chat.alert = nil } })) {
            Button("好") {}
        } message: { Text(chat.alert ?? "") }
    }

    private var header: some View {
        HStack(spacing: 4) {
            ChromeIconButton(chat.showHistory ? "返回对话" : "历史对话", icon: chat.showHistory ? "chevron.left" : "clock",
                             palette: palette) { chat.showHistory.toggle() }
            Text(chat.showHistory ? "历史对话" : chat.current.title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .help(chat.current.title)
            Spacer(minLength: 0)
            ChromeIconButton("新对话", icon: "square.and.pencil", palette: palette) { chat.newChat() }
            if !chat.showHistory {
                Menu { actions(chat.current) } label: {
                    Image(systemName: "ellipsis").frame(width: 21, height: 24)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("对话操作")
            }
            if !compact {
                ChromeIconButton(workspace.chatExpanded ? "返回分栏" : "展开对话",
                             icon: workspace.chatExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                                 palette: palette, size: 12) { workspace.chatExpanded.toggle() }
            }
            ChromeIconButton("关闭对话栏", icon: "xmark", palette: palette, size: 11) { workspace.showsChat = false }
        }
        .padding(.horizontal, 9).frame(height: 42)
    }

    @ViewBuilder private func actions(_ thread: ChatThread) -> some View {
        Button(thread.conversation.pinned ? "取消置顶" : "置顶") { thread.togglePin() }
        Button("重命名…") { name = thread.title; renaming = thread; showRename = true }
        Button("导出 Markdown…") { chat.export(thread) }.disabled(thread.turns.isEmpty)
        Divider()
        Button("删除…", role: .destructive) { deleting = thread; showDelete = true }
    }

    @State private var search = ""

    private var history: some View {
        let results = chat.threads.filter { $0.conversation.matches(search) }.sorted { lhs, rhs in
            if lhs.conversation.pinned != rhs.conversation.pinned { return lhs.conversation.pinned }
            return lhs.conversation.updated > rhs.conversation.updated
        }
        return VStack(spacing: 10) {
            TextField("搜索标题和消息", text: $search).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(spacing: 5) {
                    if results.isEmpty { Text("没有匹配的对话").foregroundStyle(palette.muted).padding() }
                    ForEach(results) { thread in
                        HStack(spacing: 6) {
                            Button { chat.select(thread) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        if thread.conversation.pinned { Image(systemName: "pin.fill").foregroundStyle(palette.accent) }
                                        Text(thread.title).fontWeight(.medium)
                                        if thread.busy { ProgressView().controlSize(.mini) }
                                    }
                                    Text(thread.conversation.updated.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(palette.muted)
                                }
                                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Menu { actions(thread) } label: { Image(systemName: "ellipsis") }
                                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                                .accessibilityLabel("管理\(thread.title)")
                        }
                        .padding(10)
                        .background(thread === chat.current ? palette.selected : .clear, in: .rect(cornerRadius: 8))
                        .contextMenu { actions(thread) }
                    }
                }
            }
        }
        .padding(12)
    }
}

private struct ThreadView: View {
    let workspace: Workspace
    let chat: ChatStore
    @Bindable var thread: ChatThread
    let palette: EditorPalette
    let openSettings: () -> Void
    private var motion = InterfaceMotion()
    @FocusState private var focused: Bool
    @State private var follow = true

    var body: some View {
        VStack(spacing: 0) {
            messages
            if let issue = thread.saveError ?? chat.client.problem ?? thread.error {
                HStack {
                    Text(issue).font(.callout).lineLimit(3).help(issue)
                    Spacer(minLength: 4)
                    if thread.saveError != nil {
                        Button("重试保存") { thread.save() }
                    } else if chat.client.problem != nil || chat.client.models.isEmpty {
                        Button("重新连接") { Task { await chat.client.connect() } }
                    } else if thread.canRetry(using: chat.client) {
                        Button("重试") { thread.retry(using: chat.client) }
                    }
                }
                .foregroundStyle(palette.muted).padding(.horizontal, 14).padding(.bottom, 8)
            }
            composer
                .animation(motion.feedback, value: thread.attachment != nil)
                .frame(maxWidth: 760)
                .padding(.horizontal, 12).padding(.bottom, 12)
        }
        .onAppear { focused = true }
        .onChange(of: chat.focusRequest) { focused = true }
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if thread.turns.isEmpty { suggestions }
                    ForEach(thread.turns) { turn in
                        ChatMessage(turn: turn, workspace: workspace, palette: palette,
                                    editable: thread.turns.last?.id == turn.id && thread.canRetry(using: chat.client))
                            .transition(turn.role == .user ? motion.detail : .identity)
                    }
                    if thread.busy {
                        if thread.partial.isEmpty {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("正在生成…").foregroundStyle(palette.muted)
                            }
                        } else {
                            ReplyText(text: thread.partial, workspace: workspace, palette: palette)
                        }
                    } else if thread.turns.last?.role == .user && thread.error == nil && thread.canRetry(using: chat.client) {
                        Button("重新生成") { thread.retry(using: chat.client) }
                    }
                    Color.clear.frame(height: 1).id("last")
                }
                .animation(motion.feedback, value: thread.turns.last(where: { $0.role == .user })?.id)
                .font(.system(size: 14))
                .frame(maxWidth: 760, alignment: .leading)
                .padding(16)
                .frame(maxWidth: .infinity)
            }
            .modifier(TrackChatScroll(follow: $follow))
            .onAppear { proxy.scrollTo("last", anchor: .bottom) }
            .onChange(of: thread.partial) { if follow { proxy.scrollTo("last", anchor: .bottom) } }
            .onChange(of: thread.turns.count) { proxy.scrollTo("last", anchor: .bottom) }
            .overlay(alignment: .bottomTrailing) {
                if !follow && !thread.turns.isEmpty {
                    Button {
                        withAnimation(motion.pane) { proxy.scrollTo("last", anchor: .bottom) }
                    } label: {
                        Image(systemName: "arrow.down")
                    }.buttonBorderShape(.circle).padding(10).help("回到最新消息")
                }
            }
        }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("AI 对话").font(.title2.weight(.semibold))
            Text("使用\(chat.client.serviceName)。点回形针可以附上代码或运行结果。")
                .foregroundStyle(palette.muted).font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if workspace.activeFile != nil {
                Button("解释当前文件") {
                    attachSource()
                    if thread.draft.isEmpty { thread.draft = "请解释这段代码的思路，并举一个输入输出示例。" }
                    focused = true
                }
                .buttonStyle(.link)
            }
            if !workspace.runner.output.isEmpty {
                Button("分析最近的运行结果") {
                    attachOutput()
                    if thread.draft.isEmpty { thread.draft = "请分析这次编译或运行的结果，指出可能的问题。" }
                    focused = true
                }
                .buttonStyle(.link)
            }
        }
        .padding(.top, 10)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let attachment = thread.attachment {
                HStack {
                    AttachmentPreview(attachment: attachment, palette: palette)
                    ChromeIconButton("移除附件", icon: "xmark", palette: palette, size: 10) { thread.attachment = nil }
                }
                .transition(motion.detail)
            }
            if chat.client.isCustom {
                Label(chat.client.serviceName, systemImage: "network")
                    .font(.caption).foregroundStyle(palette.muted)
                    .lineLimit(1).truncationMode(.middle)
            }
            TextField("输入消息，Shift + 回车换行", text: $thread.draft, axis: .vertical)
                .font(.system(size: 14))
                .textFieldStyle(.plain).lineLimit(2...6)
                .focused($focused)
                .onKeyPress(keys: [.return], phases: .down) { key in
                    guard key.modifiers.contains(.shift),
                          let field = NSApp.keyWindow?.firstResponder as? NSTextView,
                          !field.hasMarkedText() else { return .ignored }
                    field.insertText("\n", replacementRange: field.selectedRange())
                    return .handled
                }
                .onSubmit(send)
                .accessibilityLabel("聊天消息")
            HStack(spacing: 9) {
                Menu {
                    Button("选中的代码") { workspace.attachSelection() }
                    Button("当前文件", action: attachSource).disabled(workspace.activeFile == nil)
                    Button("编译和运行输出", action: attachOutput).disabled(workspace.runner.output.isEmpty)
                    Button("文本文件…") { chat.attachFile() }
                } label: { Image(systemName: "paperclip") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("附加内容")
                Menu {
                    if chat.client.isCustom {
                        Text(chat.client.configuration.model)
                    } else {
                        ForEach(chat.client.models, id: \.self) { model in
                            Button { thread.selectModel(model) } label: {
                                if model == thread.model(in: chat.client) {
                                    Label(model, systemImage: "checkmark")
                                } else { Text(model) }
                            }
                        }
                        Button("刷新本地模型") { Task { await chat.client.connect() } }
                    }
                    Divider()
                    Button("AI 服务设置…", action: openSettings)
                } label: {
                    Text(chat.client.connecting ? "正在连接…" : chat.client.models.isEmpty ? "选择模型" : thread.model(in: chat.client))
                        .lineLimit(1).truncationMode(.middle)
                }
                .disabled(thread.busy || chat.client.connecting)
                .font(.system(size: 11)).menuStyle(.borderlessButton)
                Spacer(minLength: 0)
                Button {
                    if thread.busy { thread.stop() } else { send() }
                } label: {
                    Image(systemName: thread.busy ? "stop.fill" : "arrow.up").fontWeight(.semibold)
                        .contentTransition(motion.symbol)
                        .frame(width: 21, height: 22)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .tint(thread.busy ? .red : Color(red: 0.04, green: 0.46, blue: 0.40))
                .disabled(!thread.busy && (!thread.canSend || chat.client.models.isEmpty || chat.client.connecting))
                .animation(motion.feedback, value: thread.busy)
                .animation(motion.feedback, value: thread.canSend)
                .accessibilityLabel(thread.busy ? "停止生成" : "发送消息")
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(11)
        .background(palette.editor, in: .rect(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13).strokeBorder(focused ? palette.accent : palette.border)
                .animation(motion.feedback, value: focused)
                .allowsHitTesting(false)
        }
    }

    private func send() {
        guard thread.canSend, !chat.client.connecting else { return }
        follow = true
        thread.send(using: chat.client)
        focused = true
    }

    private func attachSource() {
        if let file = workspace.activeFile { chat.attach(title: file.name, text: file.text) }
    }

    private func attachOutput() {
        chat.attach(title: "运行输出", text: workspace.runner.output, language: "text")
    }
}

private struct TrackChatScroll: ViewModifier {
    @Binding var follow: Bool

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height - geometry.visibleRect.maxY < 65
            } action: { _, nearBottom in follow = nearBottom }
        } else {
            content
        }
    }
}
