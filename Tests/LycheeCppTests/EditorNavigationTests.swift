import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct EditorNavigationTests {
    @Test func mapsTextAndCompilerColumnsToTheSameCaret() {
        let text = "第一行\r\n字🙂name\r\n" as NSString
        let expected = NSRange(location: 8, length: 0)
        #expect(EditorPosition(line: 2, column: 3).caret(in: text) == expected)
        #expect(EditorPosition(line: 2, column: 8, columnUnit: .utf8Byte).caret(in: text) == expected)
        #expect(EditorPosition(line: 3).caret(in: text).location == text.length)
        #expect(EditorPosition(line: 100).caret(in: text).location == text.length)
    }

    @Test func checksGoToLineInput() {
        #expect(EditorPosition(location: " 25 : 4 ") == EditorPosition(line: 25, column: 4))
        #expect(EditorPosition(location: "25") == EditorPosition(line: 25))
        #expect(EditorPosition(location: "25:") == nil)
        #expect(EditorPosition(location: "0") == nil)
    }

    @Test func readsCompilerDiagnosticsAcrossOutputChunks() throws {
        var buffer = BuildDiagnosticBuffer()
        let directory = URL(fileURLWithPath: "/tmp/LycheeCpp tests", isDirectory: true)
        let bytes = Data("my file.cpp:8:12: warning: 未使用标识符\nclang++: error: linker failed".utf8)
        let split = try #require(bytes.firstIndex(of: 0xE6))
        #expect(buffer.read(Data(bytes[...split]), directory: directory).isEmpty)
        let diagnostics = buffer.read(Data(bytes[bytes.index(after: split)...]), directory: directory)
        let location = try #require(diagnostics.first?.location)
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.message == "未使用标识符")
        #expect(location.url == directory.appendingPathComponent("my file.cpp"))
        #expect(location.position == EditorPosition(line: 8, column: 12, columnUnit: .utf8Byte))

        let tail = buffer.read(Data(), directory: directory, endOfStream: true)
        #expect(tail.count == 1)
        #expect(tail.first?.severity == .error)
        #expect(tail.first?.location == nil)
    }
}
