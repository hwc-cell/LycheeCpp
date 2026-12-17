import Foundation
import Observation

struct ChatTurn: Codable, Identifiable {
    enum Role: String, Codable { case user, assistant }
    var id = UUID()
    let role: Role
    let text: String
    var attachment: ChatAttachment?
    var model: String?
    var interrupted = false

    var prompt: String {
        guard let attachment else { return text }
        return text + "\n\n" + attachment.title + "\n```" + attachment.language + "\n" + attachment.text + "\n```"
    }
}

struct ChatAttachment: Codable, Equatable {
    let title: String
    let text: String
    let language: String
}

struct Conversation: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var turns: [ChatTurn] = []
    var pinned = false
    var updated = Date()
    var draft = ""
    var attachment: ChatAttachment?
    var model = ""

    var title: String {
        if !name.isEmpty { return name }
        let preview = turns.first?.text ?? draft
        let first = preview.split(whereSeparator: \.isNewline).first ?? ""
        return first.isEmpty ? "新对话" : String(first.prefix(32))
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || title.localizedCaseInsensitiveContains(query)
            || turns.contains { $0.text.localizedCaseInsensitiveContains(query) }
    }
}

struct ChatArchive {
    let directory: URL

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "LycheeCpp/Conversations")) {
        self.directory = directory
    }

    func load(onFailure: () -> Void = {}) throws -> [Conversation] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return [] }
        let urls = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        var conversations: [Conversation] = []
        for url in urls where url.pathExtension == "json" {
            do {
                let record = try JSONDecoder().decode(Conversation.self, from: Data(contentsOf: url))
                guard file(record.id).lastPathComponent == url.lastPathComponent else {
                    onFailure()
                    continue
                }
                conversations.append(record)
            } catch {
                onFailure()
            }
        }
        return conversations.sorted { $0.updated > $1.updated }
    }

    func save(_ conversation: Conversation) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let data = try JSONEncoder().encode(conversation)
        try data.write(to: file(conversation.id), options: .atomic)
    }

    func delete(_ id: UUID) throws {
        let url = file(id)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    private func file(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".json")
    }
}

@Observable
final class LocalChat {
    private(set) var models: [String] = []
    private(set) var connecting = false
    private(set) var problem: String?
    private var service: Process?
    private let endpoint = URL(string: "http://127.0.0.1:11434")!
    private let session = URLSession(configuration: .ephemeral)

    var preferredModel: String {
        let last = UserDefaults.standard.string(forKey: "chatModel") ?? ""
        if models.contains(last) { return last }
        return models.first(where: { $0 == "qwen3.5:2b" }) ?? models.first ?? ""
    }

    func connect() async {
        guard !connecting else { return }
        connecting = true
        problem = nil
        defer { connecting = false }
        do {
            do {
                models = try await listModels()
            } catch let error as URLError where error.code == .cannotConnectToHost {
                models = []
                try startService()
                for _ in 0..<30 {
                    try await Task.sleep(for: .milliseconds(200))
                    if let names = try? await listModels() {
                        models = names
                        break
                    }
                }
                if models.isEmpty { models = try await listModels() }
            }
            if models.isEmpty { problem = "Ollama 里还没有本地模型。请先在终端运行 ollama pull qwen3.5:2b。" }
        } catch {
            guard !Task.isCancelled else { return }
            models = []
            problem = "无法连接本机 Ollama。请确认已安装，或在终端运行 ollama serve。"
        }
    }

    private func listModels() async throws -> [String] {
        struct Catalog: Decodable {
            struct Entry: Decodable { let name: String }
            let models: [Entry]
        }
        let request = URLRequest(url: endpoint.appending(path: "api/tags"), timeoutInterval: 4)
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(Catalog.self, from: data).models.map(\.name)
            .filter { !$0.hasSuffix(":cloud") && !$0.hasSuffix("-cloud") }.sorted()
    }

    private func startService() throws {
        guard service?.isRunning != true else { return }
        let paths = ["/opt/homebrew/bin/ollama", "/usr/local/bin/ollama",
                     "/Applications/Ollama.app/Contents/Resources/ollama"]
        guard let executable = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let child = Process()
        child.executableURL = URL(fileURLWithPath: executable)
        child.arguments = ["serve"]
        var environment = ProcessInfo.processInfo.environment
        environment["OLLAMA_HOST"] = "127.0.0.1:11434"
        environment["OLLAMA_NO_CLOUD"] = "1"
        child.environment = environment
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.standardInput = FileHandle.nullDevice
        try child.run()
        service = child
    }

    func close() {
        if let service, service.isRunning { service.terminate() }
        service = nil
    }

    struct Packet: Decodable {
        struct Message: Decodable { let content: String }
        let message: Message?
        let done: Bool?
        let error: String?
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    func reply(to turns: [ChatTurn], model: String, receive: (String) -> Void) async throws {
        let instructions = "你是 LycheeCpp 中的对话助手。用用户的语言直接回答，也可以聊编程以外的话题。代码请用带语言的 Markdown 围栏，开始和结束的三个反引号都要单独占一行。请检查 C++ 示例的头文件、命名空间和返回值。只有用户附上的代码和文字可供参考，不能直接读取或执行本机文件。"
        var messages = [["role": "system", "content": instructions]]
        messages += turns.filter { !$0.interrupted }.map { ["role": $0.role.rawValue, "content": $0.prompt] }
        var request = URLRequest(url: endpoint.appending(path: "api/chat"), timeoutInterval: 150)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["model": model, "messages": messages, "stream": true,
                                   "options": ["num_ctx": 8192, "num_predict": 2048, "temperature": 0.35]]
        if model.hasPrefix("qwen3") || model.hasPrefix("lychee-coder") { body["think"] = false }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (stream, response) = try await session.bytes(for: request)
        let ok = (response as? HTTPURLResponse)?.statusCode == 200
        let decoder = JSONDecoder()
        for try await line in stream.lines {
            try Task.checkCancellation()
            guard let packet = try? decoder.decode(Packet.self, from: Data(line.utf8)) else {
                throw Failure(message: "模型返回了无法读取的内容，请重试。")
            }
            if let error = packet.error { throw Failure(message: error) }
            guard ok else { throw Failure(message: "模型请求失败，请检查选择的模型。") }
            if let text = packet.message?.content, !text.isEmpty { receive(text) }
            if packet.done == true { return }
        }
        throw Failure(message: "回复中断，请重试。")
    }
}
