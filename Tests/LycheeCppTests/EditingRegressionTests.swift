import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct EditingRegressionTests {
    @Test func symlinkSaveUpdatesTheTarget() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let target = folder.appendingPathComponent("source.cpp")
        let link = folder.appendingPathComponent("link.cpp")
        try "old".write(to: target, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let file = SourceFile(name: "link.cpp", url: link, text: "old")
        file.text = "new"
        try file.save(to: link)
        #expect(try String(contentsOf: target, encoding: .utf8) == "new")
        #expect(try link.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true)
    }

    @Test func externalEditsArePreserved() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try "old".write(to: url, atomically: true, encoding: .utf8)
        let file = SourceFile(name: "source.cpp", url: url, text: "old")
        file.text = "my changes"
        try "external edit".write(to: url, atomically: true, encoding: .utf8)
        #expect(throws: SourceFile.DiskConflict.self) { try file.save(to: url) }
        #expect(try String(contentsOf: url, encoding: .utf8) == "external edit")
        #expect(file.isEdited)
    }

    @Test func openingAndSavingPreservesUTF8BOM() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let prefix = Data([0xef, 0xbb, 0xbf])
        try (prefix + Data("旧内容\r\n".utf8)).write(to: url)
        let file = try SourceFile(contentsOf: url)
        #expect(file.text == "旧内容\r\n")
        file.text = "新内容\r\n"
        try file.save(to: url)
        #expect(try Data(contentsOf: url) == prefix + Data(file.text.utf8))
        try file.checkDiskVersion()
        #expect(!file.isEdited)
    }

    @Test func changesToUnicodeBytesAreEdits() {
        let file = SourceFile(name: "main.cpp", text: "é")
        file.text = "e\u{301}"
        #expect(file.isEdited)
    }

    @Test func completedWordDoesNotHijackReturn() {
        let source = "std::string" as NSString
        #expect(CppCompletionModel.shared.suggest(in: source, caret: source.length) == nil)
        #expect(CppCompletionModel.shared.suggest(in: source, caret: source.length, manually: true)?.candidates.contains("string_view") == true)
    }

    @Test func longerFencesPreserveNestedCode() {
        let fence = String(repeating: "`", count: 4)
        let snippet = "example\n```cpp\nint value;\n```"
        let attachment = ChatAttachment(title: "example.md", text: snippet, language: "md")
        let turn = ChatTurn(role: .user, text: "检查", attachment: attachment)
        #expect(turn.prompt.contains(fence + "md"))
        #expect(ChatBlock.parse(turn.prompt).last == .code(language: "md", text: snippet))
    }
}
