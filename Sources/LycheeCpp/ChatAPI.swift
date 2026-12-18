import Foundation
import Security

struct ChatConfiguration: Codable, Equatable {
    enum Provider: String, Codable { case ollama, compatible }

    var provider = Provider.ollama
    var baseURL = ""
    var model = ""
    var stream = true

    static let preference = "chatConfiguration"
    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: preference),
              let saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return saved
    }

    func validated() throws -> Self {
        var result = self
        result.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        result.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider == .compatible {
            _ = try result.endpoint()
            guard !result.model.isEmpty else { throw ChatFailure("请填写模型名称。") }
        }
        return result
    }

    func endpoint() throws -> URL {
        guard var parts = URLComponents(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil, (1...65535).contains(parts.port ?? 443) else {
            throw ChatFailure("请输入有效的 HTTP 或 HTTPS 地址，地址中请勿包含账号、密钥或查询参数。")
        }
        parts.scheme = scheme
        parts.host = host.lowercased()
        while parts.percentEncodedPath.hasSuffix("/") { parts.percentEncodedPath.removeLast() }
        if parts.percentEncodedPath.isEmpty { parts.percentEncodedPath = "/v1" }
        if !parts.percentEncodedPath.hasSuffix("/chat/completions") {
            parts.percentEncodedPath += "/chat/completions"
        }
        guard let url = parts.url else { throw ChatFailure("无法解析 Base URL。") }
        return url
    }
}

struct ChatFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum APIKeychain {
    private static func query(_ endpoint: URL) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "local.lycheecpp.editor.chat",
         kSecAttrAccount as String: endpoint.absoluteString]
    }

    static func read(for endpoint: URL) throws -> String {
        var attributes = query(endpoint)
        attributes[kSecReturnData as String] = true
        attributes[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(attributes as CFDictionary, &result)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let bytes = result as? Data, let key = String(data: bytes, encoding: .utf8) else {
            throw ChatFailure("无法读取钥匙串中的 API Key，请检查钥匙串权限。")
        }
        return key
    }

    static func store(_ key: String, for endpoint: URL) throws {
        let attributes = query(endpoint)
        if key.isEmpty {
            let status = SecItemDelete(attributes as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw ChatFailure("无法清除钥匙串中的 API Key。")
            }
            return
        }
        let changes = [kSecValueData as String: Data(key.utf8)]
        var status = SecItemUpdate(attributes as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound {
            var entry = attributes
            entry[kSecValueData as String] = Data(key.utf8)
            entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(entry as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ChatFailure("无法保存 API Key，请检查钥匙串权限。") }
    }
}

private final class RefuseRedirects: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask,
                                willPerformHTTPRedirection response: HTTPURLResponse,
                                newRequest request: URLRequest) async -> URLRequest? { nil }
}

enum ChatAPI {
    private static let session = URLSession(configuration: .ephemeral, delegate: RefuseRedirects(), delegateQueue: nil)

    static func request(configuration: ChatConfiguration, key: String, messages: [[String: String]]) throws -> URLRequest {
        let settings = try configuration.validated()
        var request = URLRequest(url: try settings.endpoint(), timeoutInterval: 150)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(settings.stream ? "text/event-stream, application/json" : "application/json", forHTTPHeaderField: "Accept")
        if !key.isEmpty {
            guard !key.contains(where: { $0.isWhitespace || $0.isNewline }) else {
                throw ChatFailure("API Key 中含有空白字符。")
            }
            request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = ["model": settings.model, "messages": messages, "stream": settings.stream]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    struct ResponsePart {
        let text: String
        let finished: Bool

        init(data: Data) throws {
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ChatFailure("响应格式不符合 Chat Completions 规范，请核对接口地址。")
            }
            guard object["error"] == nil || object["error"] is NSNull else {
                throw ChatFailure("服务返回错误，请检查模型名称、访问权限和可用额度。")
            }
            guard let choices = object["choices"] as? [[String: Any]] else {
                throw ChatFailure("响应中缺少 choices，请检查 API 兼容格式。")
            }
            guard let choice = choices.first else {
                text = ""
                finished = false
                return
            }
            let message = (choice["delta"] ?? choice["message"]) as? [String: Any]
            if let parts = message?["content"] as? [[String: Any]] {
                text = parts.compactMap { $0["text"] as? String }.joined()
            } else {
                text = message?["content"] as? String ?? ""
            }
            finished = choice["finish_reason"] is String || choice["message"] != nil
        }
    }

    static func reply(configuration: ChatConfiguration, key: String, messages: [[String: String]],
                      receive: (String) -> Void) async throws {
        let request = try request(configuration: configuration, key: key, messages: messages)
        let (bytes, response) = try await session.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: break
        case 300..<400: throw ChatFailure("服务要求重定向，请填写最终接口地址。")
        case 401, 403: throw ChatFailure("认证失败，请检查 API Key 和模型访问权限（HTTP \(status)）。")
        case 404: throw ChatFailure("接口或模型不存在，请检查 Base URL 和模型名称。")
        case 429: throw ChatFailure("请求过于频繁或额度不足，请稍后重试。")
        default: throw ChatFailure("API 请求失败（HTTP \(status)），请检查配置。")
        }

        var received = false
        var streaming = false
        var finished = false
        var json = ""
        for try await line in bytes.lines {
            try Task.checkCancellation()
            if line.hasPrefix(":") || line.hasPrefix("event:") || line.hasPrefix("id:") || line.hasPrefix("retry:") {
                continue
            }
            if line.hasPrefix("data:") {
                streaming = true
                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if payload.isEmpty { continue }
                if payload == "[DONE]" { finished = true; break }
                let part = try ResponsePart(data: Data(payload.utf8))
                if !part.text.isEmpty { received = true; receive(part.text) }
                if part.finished { finished = true; break }
            } else if !streaming {
                json += line
            }
        }
        try Task.checkCancellation()
        if !streaming {
            let part = try ResponsePart(data: Data(json.utf8))
            if !part.text.isEmpty { received = true; receive(part.text) }
            finished = true
        }
        guard finished else { throw ChatFailure("连接意外中断，请重试。") }
        guard received else { throw ChatFailure("服务未返回可显示的文字，请检查模型或关闭流式回复。") }
    }
}
