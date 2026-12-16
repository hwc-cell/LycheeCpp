import AppKit
import Testing
@testable import LycheeCpp

@MainActor
struct TerminalShortcutsTests {
    @Test func handlesControlCharactersAndOrdinaryLetters() throws {
        for value in UInt8(1)...26 {
            let letter = String(UnicodeScalar(value + 96))
            let control = String(UnicodeScalar(value))
            for plain in [letter, letter.uppercased(), control, ""] {
                let event = try keyEvent(control, plain, flags: .control)
                let key = try #require(TerminalControlKey(event))
                #expect(key.byte == value)
                #expect(key.normalized(event).charactersIgnoringModifiers?.lowercased() == letter)
            }
        }
    }

    @Test func leavesApplicationAndFunctionKeysAlone() throws {
        for flags: NSEvent.ModifierFlags in [[], .command, [.control, .command], [.control, .option], [.control, .function]] {
            let event = try keyEvent("c", "c", flags: flags)
            #expect(TerminalControlKey(event) == nil)
        }
        let toggle = try keyEvent("`", "`", flags: .control, code: 50)
        #expect(TerminalControlKey(toggle) == nil)
        let tab = try keyEvent("\t", "\t", flags: .control, code: 48)
        #expect(TerminalControlKey(tab) == nil)
    }

    private func keyEvent(_ text: String, _ plain: String, flags: NSEvent.ModifierFlags, code: UInt16 = 8) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                      windowNumber: 0, context: nil, characters: text,
                                      charactersIgnoringModifiers: plain, isARepeat: false, keyCode: code))
    }
}
