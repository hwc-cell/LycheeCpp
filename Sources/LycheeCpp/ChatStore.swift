import AppKit
import UniformTypeIdentifiers
import Observation

@Observable
final class ChatThread: Identifiable {
    let id: UUID
    private(set) var conversation: Conversation
    private let archive: ChatArchive
    private var generation: UUID?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    private(set) var partial = ""
    var error: String?
    var saveError: String?
    var busy: Bool { generation != nil }
    var title: String { conversation.title }
    var turns: [ChatTurn] { conversation.turns }
    var canSend: Bool {
        !busy && (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachment != nil)
    }

    var draft: String {
        get { conversation.draft }
        set {
            conversation.draft = newValue
            pendingSave?.cancel()
            pendingSave = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                if !Task.isCancelled { self?.save() }
            }
        }
    }

    var attachment: ChatAttachment? {
        get { conversation.attachment }
        set { conversation.attachment = newValue; save() }
    }

    init(_ conversation: Conversation, archive: ChatArchive) {
        self.conversation = conversation
        self.id = conversation.id
        self.archive = archive
    }

    func rename(_ name: String) {
        conversation.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    func togglePin() {
        conversation.pinned.toggle()
        save()
    }

    func selectModel(_ model: String) {
        conversation.model = model
        UserDefaults.standard.set(model, forKey: "chatModel")
        save()
    }

    func model(in client: ChatClient) -> String {
        client.models.contains(conversation.model) ? conversation.model : client.preferredModel
    }

    func send(using client: ChatClient) {
        guard canSend, !model(in: client).isEmpty else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let turn = ChatTurn(role: .user, text: text.isEmpty ? "请解释附件内容。" : text,
                            attachment: attachment, serviceID: client.serviceID)
        conversation.turns.append(turn)
        conversation.attachment = nil
        conversation.draft = ""
        generate(using: client)
    }

    func canRetry(using client: ChatClient) -> Bool {
        guard let question = turns.last(where: { $0.role == .user }) else { return false }
        return question.serviceID == client.serviceID && !busy && !client.connecting && !model(in: client).isEmpty
    }

    func retry(using client: ChatClient) {
        guard canRetry(using: client) else { return }
        generate(using: client, replacingLast: turns.last?.role == .assistant)
    }

    private var pendingServiceID: String?

    static func history(for turns: [ChatTurn], serviceID: String?) -> [ChatTurn] {
        guard let last = turns.last, last.role == .user else { return [] }
        var history: [ChatTurn] = []
        for (index, turn) in turns.dropLast().enumerated() where turn.role == .assistant {
            guard index > 0, !turn.interrupted, turn.serviceID == serviceID else { continue }
            let question = turns[index - 1]
            if question.role == .user, question.serviceID == serviceID {
                history.append(contentsOf: [question, turn])
            }
        }
        return history + [last]
    }

    private func generate(using client: ChatClient, replacingLast: Bool = false) {
        let model = model(in: client)
        let token = UUID()
        generation = token
        conversation.model = model
        conversation.updated = Date()
        error = nil
        partial = ""
        save()
        pendingServiceID = client.serviceID
        let questions = replacingLast ? Array(turns.dropLast()) : turns
        let history = Self.history(for: questions, serviceID: client.serviceID)
        task = Task { [weak self] in
            do {
                try Task.checkCancellation()
                try await client.reply(to: history, model: model) { chunk in
                    guard let self, self.generation == token else { return }
                    self.partial += chunk
                }
                guard let self, generation == token else { return }
                if partial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    throw ChatFailure("模型未返回文字，请重试或切换模型。")
                }
                if replacingLast { conversation.turns.removeLast() }
                finish(interrupted: false)
            } catch {
                guard let self, generation == token else { return }
                self.error = "回复失败。\(error.localizedDescription)"
                finish(interrupted: true)
            }
        }
    }

    func stop() {
        guard busy else { return }
        task?.cancel()
        error = "已停止生成"
        finish(interrupted: true)
    }

    private func finish(interrupted: Bool) {
        if !partial.isEmpty && !(interrupted && turns.last?.role == .assistant) {
            conversation.turns.append(ChatTurn(role: .assistant, text: partial, model: conversation.model,
                                               interrupted: interrupted, serviceID: pendingServiceID))
        }
        partial = ""
        generation = nil
        task = nil
        conversation.updated = Date()
        save()
    }

    func save() {
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try archive.save(conversation)
            saveError = nil
        } catch {
            saveError = "保存对话失败，请检查磁盘空间。"
        }
    }

    func flush() {
        if busy { stop() }
        if pendingSave != nil || saveError != nil { save() }
    }

    func remove() throws {
        flush()
        try archive.delete(id)
    }

    func branch(at turn: ChatTurn) -> Conversation? {
        guard turn.role == .user, let index = turns.firstIndex(where: { $0.id == turn.id }) else { return nil }
        return Conversation(turns: Array(turns.prefix(index)), draft: turn.text,
                            attachment: turn.attachment, model: conversation.model)
    }

    func markdown() -> String {
        let body = turns.map { turn in
            let author = turn.role == .user ? "我" : turn.model ?? "AI"
            return "## " + author + "\n\n" + turn.prompt
        }.joined(separator: "\n\n")
        return "# " + title + "\n\n" + body
    }
}

@Observable
final class ChatStore {
    let client = ChatClient()
    private let archive: ChatArchive
    private(set) var threads: [ChatThread]
    var current: ChatThread
    var alert: String?
    var showHistory = false
    var focusRequest = UUID()

    init(archive: ChatArchive = ChatArchive()) {
        self.archive = archive
        var loaded: [Conversation] = []
        var failed = false
        do { loaded = try archive.load(onFailure: { failed = true }) } catch { failed = true }
        let threads = loaded.map { ChatThread($0, archive: archive) }
        let initial = threads.first ?? ChatThread(Conversation(), archive: archive)
        current = initial
        self.threads = threads.isEmpty ? [initial] : threads
        if failed { alert = "部分本地对话读取失败，请检查对话目录。" }
    }

    func apply(_ settings: ChatConfiguration, newKey: String? = nil) throws {
        guard !threads.contains(where: { $0.busy }) else {
            throw ChatFailure("请先停止正在生成的回复，或等回复完成再切换服务。")
        }
        let validated = try settings.validated()
        if validated.provider == .compatible, let newKey {
            try APIKeychain.store(newKey, for: validated.endpoint())
        }
        let previous = client.serviceID
        try client.configure(validated)
        if previous != client.serviceID {
            newChat()
        }
    }

    func select(_ thread: ChatThread) {
        current = thread
        showHistory = false
        focusRequest = UUID()
    }

    func newChat(from turn: ChatTurn? = nil) {
        if turn == nil, let empty = threads.first(where: {
            $0.turns.isEmpty && $0.draft.isEmpty && $0.attachment == nil && $0.conversation.name.isEmpty
        }) {
            select(empty)
            return
        }
        let record = turn.flatMap { current.branch(at: $0) } ?? Conversation(model: current.model(in: client))
        let thread = ChatThread(record, archive: archive)
        threads.insert(thread, at: 0)
        select(thread)
        if turn != nil { thread.save() }
    }

    func delete(_ thread: ChatThread) {
        do {
            try thread.remove()
            threads.removeAll { $0.id == thread.id }
            if threads.isEmpty { threads.append(ChatThread(Conversation(), archive: archive)) }
            if current === thread { current = threads[0] }
        } catch {
            alert = "无法删除本地对话。"
        }
    }

    func export(_ thread: ChatThread) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "LycheeCpp 对话.md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try thread.markdown().write(to: url, atomically: true, encoding: .utf8) }
        catch { alert = "导出失败。\(error.localizedDescription)" }
    }

    func attachFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.text, .sourceCode, .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let data = try file.read(upToCount: 65_537) ?? Data()
            guard data.count <= 65_536, let text = String(data: data, encoding: .utf8) else {
                alert = "请选择不超过 64 KB 的 UTF-8 文本文件。"
                return
            }
            attach(title: url.lastPathComponent, text: text, language: url.pathExtension)
        } catch { alert = "读取失败。\(error.localizedDescription)" }
    }

    func attach(title: String, text: String, language: String = "cpp") {
        guard !text.isEmpty else { alert = "没有可以附加的内容。"; return }
        guard text.utf8.count <= 65_536 else { alert = "内容超过 64 KB，请选取相关片段。"; return }
        current.attachment = ChatAttachment(title: title, text: text, language: language)
        focusRequest = UUID()
    }

    func close() {
        for thread in threads { thread.flush() }
        client.close()
    }
}
