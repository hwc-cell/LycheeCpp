import AppKit
import SwiftTerm

final class WorkspaceWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown || event.type == .keyUp,
              let terminal = firstResponder as? TerminalView,
              !terminal.hasMarkedText(),
              let key = TerminalControlKey(event) else {
            super.sendEvent(event)
            return
        }

        // Let SwiftTerm encode press/repeat/release for programs that negotiate Kitty.
        if !terminal.getTerminal().keyboardEnhancementFlags.isEmpty {
            let normalized = key.normalized(event)
            if event.type == .keyDown { terminal.keyDown(with: normalized) }
            else { terminal.keyUp(with: normalized) }
        } else if event.type == .keyDown {
            terminal.selection.active = false
            terminal.send([key.byte])
        }
    }
}

struct TerminalControlKey {
    let byte: UInt8

    init?(_ event: NSEvent) {
        let flags = event.modifierFlags
        guard flags.contains(.control), flags.isDisjoint(with: [.option, .command, .function, .numericPad]),
              ![36, 48, 51, 53].contains(event.keyCode) else { return nil }

        // Some input sources already supply the control byte in both character fields.
        let plain = event.charactersIgnoringModifiers ?? ""
        if let value = event.characters?.utf8.first, event.characters?.utf8.count == 1, (1...26).contains(value) {
            byte = value
        } else if let value = plain.utf8.first, plain.utf8.count == 1,
                  (65...90).contains(value) || (97...122).contains(value) {
            byte = value & 0x1f
        } else {
            return nil
        }
    }

    func normalized(_ event: NSEvent) -> NSEvent {
        let letter = String(UnicodeScalar(byte + 96))
        guard event.charactersIgnoringModifiers?.lowercased() != letter else { return event }
        return NSEvent.keyEvent(with: event.type, location: event.locationInWindow, modifierFlags: event.modifierFlags,
                                timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil,
                                characters: event.characters ?? "", charactersIgnoringModifiers: letter,
                                isARepeat: event.isARepeat, keyCode: event.keyCode) ?? event
    }
}
