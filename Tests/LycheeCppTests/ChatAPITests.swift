import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct ChatAPITests {
    @Test func buildsCompatibleEndpointWithoutDoubleSuffix() throws {
        for base in ["https://example.com", "https://example.com/v1/", "https://example.com/v1/chat/completions/"] {
            let configuration = ChatConfiguration(provider: .compatible, baseURL: base, model: "model")
            #expect(try configuration.endpoint().absoluteString == "https://example.com/v1/chat/completions")
        }
        let gateway = ChatConfiguration(provider: .compatible, baseURL: "http://127.0.0.1:8444/tenant/v2/", model: "x")
        #expect(try gateway.endpoint().path == "/tenant/v2/chat/completions")
        for invalid in ["", "example.com", "file:///temp", "https://user@example.com", "https://example.com?key=value"] {
            #expect(throws: ChatFailure.self) {
                try ChatConfiguration(provider: .compatible, baseURL: invalid, model: "x").validated()
            }
        }
    }

    @Test func keepsAuthorizationOutOfSettingsAndMessages() throws {
        let secret = UUID().uuidString
        let configuration = ChatConfiguration(provider: .compatible, baseURL: "https://example.com", model: "  custom  ", stream: false)
        let messages = [["role": "user", "content": "测试"]]
        let request = try ChatAPI.request(configuration: configuration, key: secret, messages: messages)
        let body = try #require(request.httpBody)
        let payload = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(payload["model"] as? String == "custom")
        #expect(payload["stream"] as? Bool == false)
        #expect(payload["messages"] as? [[String: String]] == messages)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + secret)
        #expect(!String(decoding: body, as: UTF8.self).contains(secret))
        #expect(!String(decoding: try JSONEncoder().encode(configuration), as: UTF8.self).contains(secret))
        #expect(try ChatAPI.request(configuration: configuration, key: "", messages: messages)
            .value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func decodesDeltaMessageAndProviderFailure() throws {
        let event = try ChatAPI.ResponsePart(data: Data(#"{"choices":[{"delta":{"content":"第一段"}}]}"#.utf8))
        #expect(event.text == "第一段")
        #expect(!event.finished)
        let response = try ChatAPI.ResponsePart(data: Data(#"{"choices":[{"message":{"content":"完整回复"}}]}"#.utf8))
        #expect(response.text == "完整回复")
        #expect(response.finished)
        #expect(throws: ChatFailure.self) {
            try ChatAPI.ResponsePart(data: Data(#"{"error":{"message":"rejected"}}"#.utf8))
        }
    }

    @Test func sendsOnlyCompleteHistoryForThisService() throws {
        let a = "https://example.com/v1/chat/completions"
        let history = [
            ChatTurn(role: .user, text: "local"),
            ChatTurn(role: .assistant, text: "local answer"),
            ChatTurn(role: .user, text: "first", serviceID: a),
            ChatTurn(role: .assistant, text: "answer", serviceID: a),
            ChatTurn(role: .user, text: "cancelled", serviceID: a),
            ChatTurn(role: .assistant, text: "half", interrupted: true, serviceID: a),
            ChatTurn(role: .user, text: "network failure", serviceID: a),
            ChatTurn(role: .user, text: "new", serviceID: a)
        ]
        #expect(ChatThread.history(for: history, serviceID: a).map(\.text) == ["first", "answer", "new"])
        let old = try JSONDecoder().decode(ChatTurn.self, from: JSONEncoder().encode(history[0]))
        #expect(old.serviceID == nil)
    }
}
