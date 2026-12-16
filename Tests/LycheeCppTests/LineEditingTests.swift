import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct LineEditingTests {
    @Test func commentAndUndoAcrossUnicodeAndBlankLines() throws {
        let source = "  int 数字;\r\n\r\n  return 1;\r\nnext" as NSString
        let selection = NSRange(location: 0, length: source.range(of: "next").location)
        let edit = try #require(LineCommand.comment.edit(source, selection: selection, width: 4))
        let result = source.replacingCharacters(in: edit.range, with: edit.replacement) as NSString
        #expect(result as String == "  // int 数字;\r\n\r\n  // return 1;\r\nnext")
        let undo = try #require(LineCommand.comment.edit(result, selection: edit.selection, width: 4))
        #expect(result.replacingCharacters(in: undo.range, with: undo.replacement) == source as String)
    }

    @Test func blockIndentationRespectsWidth() throws {
        let text = "a\nb\nc" as NSString
        let indent = try #require(LineCommand.indent.edit(text, selection: NSRange(location: 0, length: 4), width: 2))
        #expect(indent.replacement == "  a\n  b\n")
        let outdent = try #require(LineCommand.outdent.edit(indent.replacement as NSString, selection: indent.selection, width: 2))
        #expect(outdent.replacement == "a\nb\n")
    }

    @Test func duplicateAndMoveFinalLineWithoutNewline() throws {
        let text = "one\ntwo" as NSString
        let caret = NSRange(location: 5, length: 0)
        let duplicate = try #require(LineCommand.duplicate.edit(text, selection: caret, width: 4))
        #expect(text.replacingCharacters(in: duplicate.range, with: duplicate.replacement) == "one\ntwo\ntwo")
        #expect(duplicate.selection.location == 9)
        let up = try #require(LineCommand.up.edit(text, selection: caret, width: 4))
        #expect(up.replacement == "two\none")
        #expect(up.selection.location == 1)
        let down = try #require(LineCommand.down.edit(up.replacement as NSString, selection: up.selection, width: 4))
        #expect(down.replacement == text as String)
        #expect(down.selection == caret)
        #expect(LineCommand.down.edit(text, selection: caret, width: 4) == nil)
    }
}
