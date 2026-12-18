import SwiftUI

struct ChatPreferences: View {
    let chat: ChatStore
    @State private var settings: ChatConfiguration
    @State private var key = ""
    @State private var removeKey = false
    @State private var testing = false
    @State private var status = ""
    @State private var failed = false
    @State private var testTask: Task<Void, Never>?

    init(chat: ChatStore) {
        self.chat = chat
        _settings = State(initialValue: chat.client.configuration)
    }

    var body: some View {
        Form {
            Section {
                Picker("服务", selection: $settings.provider) {
                    Text("本机 Ollama").tag(ChatConfiguration.Provider.ollama)
                    Text("OpenAI 兼容").tag(ChatConfiguration.Provider.compatible)
                }
                .pickerStyle(.segmented)
            }
            if settings.provider == .compatible {
                Section {
                    TextField("Base URL", text: $settings.baseURL, prompt: Text("https://api.openai.com/v1"))
                        .autocorrectionDisabled()
                    SecureField("API Key", text: $key, prompt: Text(removeKey ? "保存后清除" : "留空则沿用此地址已保存的密钥"))
                        .onChange(of: key) { if !key.isEmpty { removeKey = false } }
                    TextField("模型", text: $settings.model, prompt: Text("填写服务商提供的模型 ID"))
                        .autocorrectionDisabled()
                    Toggle("流式回复", isOn: $settings.stream)
                    Toggle("清除该地址的已存密钥", isOn: $removeKey)
                        .onChange(of: removeKey) { if removeKey { key = "" } }
                } footer: {
                    Text("密钥按接口地址保存在 macOS 钥匙串。消息与附件将发送到指定服务。测试连接只发送一条简短测试消息。")
                }
            } else {
                Section {
                    Text("使用本机 Ollama 的模型。在聊天输入框下方切换模型。")
                }
            }
            Section {
                HStack {
                    if testing { ProgressView().controlSize(.small) }
                    Text(status).font(.callout).foregroundStyle(failed ? Color.red : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    if settings.provider == .compatible {
                        Button("测试连接", action: test).fixedSize()
                    }
                    Button("保存", action: save).buttonStyle(.borderedProminent).fixedSize()
                }
            }
        }
        .formStyle(.grouped)
        .disabled(testing)
        .onChange(of: settings) { old, updated in
            status = ""
            if old.provider != updated.provider || old.baseURL != updated.baseURL {
                removeKey = false
                key = ""
            }
        }
        .onChange(of: key) { if !key.isEmpty { status = "" } }
        .onDisappear {
            testTask?.cancel()
            testing = false
            key = ""
            removeKey = false
        }
    }

    private func save() {
        do {
            var validated = try settings.validated()
            if validated.provider == .ollama {
                validated = chat.client.configuration
                validated.provider = .ollama
            }
            var updatedKey: String?
            if validated.provider == .compatible && (removeKey || !key.isEmpty) {
                let secret = key.trimmingCharacters(in: .whitespacesAndNewlines)
                guard removeKey || (!secret.isEmpty && !secret.contains(where: \.isWhitespace)) else {
                    throw ChatFailure("请检查 API Key 中的空白字符。")
                }
                updatedKey = removeKey ? "" : secret
            }
            try chat.apply(validated, newKey: updatedKey)
            key = ""
            removeKey = false
            status = "设置已保存"
            failed = false
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }

    private func test() {
        testing = true
        failed = false
        status = "连接中…"
        testTask = Task {
            defer { testing = false }
            do {
                let configuration = try settings.validated()
                let entered = key.trimmingCharacters(in: .whitespacesAndNewlines)
                let secret = try entered.isEmpty && !removeKey ? APIKeychain.read(for: configuration.endpoint()) : entered
                try await ChatAPI.reply(configuration: configuration, key: secret,
                                        messages: [["role": "user", "content": "Reply with OK."]]) { _ in }
                status = "连接成功"
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                status = error.localizedDescription
            }
        }
    }
}
