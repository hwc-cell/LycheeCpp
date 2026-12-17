import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct ChatTests {
    @Test func historySurvivesBrokenNeighborAndDeletesOnlyOneThread() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = ChatArchive(directory: folder)
        let original = ChatStore(archive: archive)
        original.current.draft = "输入示例"
        original.current.attachment = ChatAttachment(title: "main.cpp", text: "int a;", language: "cpp")
        original.current.rename("读取数据")
        original.current.togglePin()
        let first = original.current.id
        original.newChat()
        original.current.draft = "另一个草稿"
        original.close()
        try Data("broken".utf8).write(to: folder.appending(path: "broken.json"))
        let restored = ChatStore(archive: archive)
        #expect(restored.alert != nil)
        #expect(restored.threads.count == 2)
        let found = try #require(restored.threads.first(where: { $0.id == first }))
        #expect(found.title == "读取数据")
        #expect(found.draft == "输入示例")
        #expect(found.attachment?.text == "int a;")
        #expect(found.conversation.pinned)
        restored.delete(found)
        #expect(try archive.load().map(\.draft) == ["另一个草稿"])
    }

    @Test func branchingPreservesOriginalContextAndCode() throws {
        let attachment = ChatAttachment(title: "选区", text: "return 3;", language: "cpp")
        let question = ChatTurn(role: .user, text: "解释它", attachment: attachment)
        let original = Conversation(turns: [
            ChatTurn(role: .user, text: "你好"), ChatTurn(role: .assistant, text: "好"),
            question, ChatTurn(role: .assistant, text: "返回整数")
        ])
        let thread = ChatThread(original, archive: ChatArchive())
        let branch = try #require(thread.branch(at: question))
        #expect(branch.turns.count == 2)
        #expect(branch.id != original.id)
        #expect(branch.draft == question.text)
        #expect(branch.attachment == attachment)
        #expect(thread.turns.count == 4)
        #expect(original.matches("整数"))
        #expect(thread.markdown().contains("return 3;"))
    }

    @Test func handlesStreamingAndClosedCodeFences() {
        let fence = String(repeating: "`", count: 3)
        let text = "示例\n" + fence + "cpp\nint a;"
        let expected: [ChatBlock] = [.prose("示例"), .code(language: "cpp", text: "int a;")]
        #expect(ChatBlock.parse(text) == expected)
        #expect(ChatBlock.parse(text + "\n" + fence + "\n说明") == expected + [.prose("说明")])
    }
}
