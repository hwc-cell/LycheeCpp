import SwiftUI

enum ChatBlock: Equatable {
    case prose(String)
    case code(language: String, text: String)

    static func parse(_ text: String) -> [ChatBlock] {
        var result: [ChatBlock] = []
        var language: String?
        var fence = ""
        var lines: [String] = []
        func flush() {
            let content = lines.joined(separator: "\n")
            if let language {
                result.append(.code(language: language, text: content))
            } else if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                result.append(.prose(content.trimmingCharacters(in: .newlines)))
            }
            lines.removeAll()
        }
        for line in text.components(separatedBy: "\n") {
            let clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let ticks = clean.prefix { $0 == "`" }
            if language == nil && ticks.count >= 3 {
                flush()
                fence = String(ticks)
                language = String(clean.dropFirst(ticks.count)).trimmingCharacters(in: .whitespaces)
            } else if language != nil && ticks.count >= fence.count && ticks.count == clean.count {
                flush()
                language = nil
            } else if language != nil, clean.hasSuffix(fence),
                      let marker = line.range(of: fence, options: .backwards) {
                // Some models close a fence on the last line of the snippet.
                lines.append(String(line[..<marker.lowerBound]))
                flush()
                language = nil
            } else {
                lines.append(line)
            }
        }
        flush()
        return result
    }
}

struct ChatMessage: View {
    let turn: ChatTurn
    let workspace: Workspace
    let palette: EditorPalette
    let editable: Bool
    @State private var copied = false

    var body: some View {
        VStack(alignment: turn.role == .user ? .trailing : .leading, spacing: 6) {
            if turn.role == .user {
                if let attachment = turn.attachment {
                    AttachmentPreview(attachment: attachment, palette: palette)
                }
                Text(verbatim: turn.text)
                    .padding(.vertical, 9).padding(.horizontal, 12)
                    .background(palette.selected, in: .rect(cornerRadius: 13))
                    .padding(.leading, 26)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "sparkle").foregroundStyle(palette.accent)
                    Text(turn.model ?? "AI").lineLimit(1)
                    if turn.interrupted { Text("已中断") }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.muted)
                ReplyText(text: turn.text, workspace: workspace, palette: palette)
            }
            HStack(spacing: 4) {
                ChromeIconButton(copied ? "已复制" : "复制消息", icon: copied ? "checkmark" : "doc.on.doc",
                                 palette: palette, size: 11) {
                    copyText(turn.text)
                    copied = true
                }
                .task(id: copied) {
                    guard copied else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
                if turn.role == .user {
                    ChromeIconButton("在新对话中编辑", icon: "pencil", palette: palette, size: 12) {
                        workspace.chat.newChat(from: turn)
                    }
                } else if editable {
                    ChromeIconButton("重新生成", icon: "arrow.clockwise", palette: palette, size: 12) {
                        workspace.chat.current.retry(using: workspace.chat.client)
                    }
                    .disabled(workspace.chat.client.models.isEmpty)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: turn.role == .user ? .trailing : .leading)
        .textSelection(.enabled)
    }
}

struct AttachmentPreview: View {
    let attachment: ChatAttachment
    let palette: EditorPalette
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            Label(attachment.title, systemImage: "paperclip")
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1).truncationMode(.middle)
                .foregroundStyle(palette.accent)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open) {
            ScrollView([.vertical, .horizontal]) {
                Text(verbatim: attachment.text)
                    .textSelection(.enabled).font(.system(size: 12, design: .monospaced))
                    .padding(14)
            }
            .frame(width: 400, height: 260)
        }
    }
}

struct ReplyText: View {
    let text: String
    let workspace: Workspace
    let palette: EditorPalette

    var body: some View {
        let blocks = ChatBlock.parse(text)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks.indices, id: \.self) { index in
                switch blocks[index] {
                case .prose(let content):
                    Text(Self.markdown(content))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                case let .code(language, code):
                    VStack(spacing: 0) {
                        HStack(spacing: 4) {
                            Text(language.isEmpty ? "代码" : language)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                            Spacer()
                            ChromeIconButton("复制代码", icon: "doc.on.doc", palette: palette, size: 11) {
                                copyText(code)
                            }
                            ChromeIconButton("插入编辑器光标处", icon: "text.insert", palette: palette, size: 12) {
                                workspace.insertChatCode(code)
                            }
                            .disabled(workspace.activeFile == nil)
                            ChromeIconButton("在新标签中打开代码", icon: "plus.square", palette: palette, size: 12) {
                                workspace.newFile()
                                workspace.activeFile?.text = code
                                workspace.chatExpanded = false
                            }
                        }
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .foregroundStyle(palette.muted)
                        .background(palette.shell)
                        ScrollView(.horizontal) {
                            Text(verbatim: code)
                                .font(.system(size: 12, design: .monospaced))
                                .lineSpacing(3)
                                .fixedSize()
                                .padding(11)
                        }
                    }
                    .background(palette.editor)
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(palette.border).allowsHitTesting(false) }
                }
            }
        }
        .textSelection(.enabled)
    }

    private static func markdown(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

private func copyText(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}
