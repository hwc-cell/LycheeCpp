import AppKit

enum LineCommand {
    case comment, indent, outdent, duplicate, up, down

    struct Edit {
        let range: NSRange
        let replacement: String
        let selection: NSRange
    }

    func edit(_ text: NSString, selection: NSRange, width: Int) -> Edit? {
        let block = text.lineRange(for: selection)
        let original = text.substring(with: block)
        let newline = original.first(where: \.isNewline).map(String.init)
            ?? (text.contains("\r\n") ? "\r\n" : "\n")
        let hasBreak = original.last?.isNewline == true
        let lastBreak = hasBreak ? String(original.suffix(1)) : ""
        let body = hasBreak ? String(original.dropLast()) : original

        switch self {
        case .duplicate:
            let copy = hasBreak ? original : newline + original
            let shift = copy.utf16.count
            return Edit(range: NSRange(location: NSMaxRange(block), length: 0), replacement: copy,
                        selection: NSRange(location: selection.location + shift, length: selection.length))
        case .up, .down:
            let adjacent: NSRange
            if self == .up {
                guard block.location > 0 else { return nil }
                adjacent = text.lineRange(for: NSRange(location: block.location - 1, length: 0))
            } else {
                guard NSMaxRange(block) < text.length else { return nil }
                adjacent = text.lineRange(for: NSRange(location: NSMaxRange(block), length: 0))
            }
            let other = text.substring(with: adjacent)
            let otherHasBreak = other.last?.isNewline == true
            let otherBody = otherHasBreak ? String(other.dropLast()) : other
            let otherBreak = otherHasBreak ? String(other.suffix(1)) : ""
            let replacement = self == .up
                ? body + otherBreak + otherBody + lastBreak
                : otherBody + lastBreak + body + otherBreak
            let shift = self == .up ? -adjacent.length : (otherBody + lastBreak).utf16.count
            let movedLength = body.utf16.count + otherBreak.utf16.count
            let selectedCount = min(selection.length, movedLength - (selection.location - block.location))
            return Edit(range: NSUnionRange(block, adjacent), replacement: replacement,
                        selection: NSRange(location: selection.location + shift, length: max(0, selectedCount)))
        case .comment, .indent, .outdent:
            break
        }

        var lines: [String] = []
        var offset = block.location
        repeat {
            let range = text.lineRange(for: NSRange(location: offset, length: 0))
            lines.append(text.substring(with: range))
            offset = NSMaxRange(range)
        } while offset < NSMaxRange(block)

        let uncomment = self == .comment && lines.allSatisfy { line in
            let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
            return trimmed.hasPrefix("//") || trimmed.first?.isNewline == true || trimmed.isEmpty
        } && original.contains("//")
        let spaces = String(repeating: " ", count: width)
        var replacement = ""
        var caret = selection.location
        for line in lines {
            let leading = line.prefix { $0 == " " || $0 == "\t" }
            let content = line.dropFirst(leading.count)
            let updated: String
            switch self {
            case .indent:
                updated = spaces + line
            case .outdent:
                let remove = line.first == "\t" ? 1 : line.prefix(width).prefix(while: { $0 == " " }).count
                updated = String(line.dropFirst(remove))
            case .comment where lines.count > 1 && (content.isEmpty || content.first?.isNewline == true):
                updated = line
            case .comment where uncomment:
                updated = String(leading) + content.dropFirst(content.hasPrefix("// ") ? 3 : 2)
            case .comment:
                updated = String(leading) + "// " + content
            default:
                return nil
            }
            if selection.length == 0 {
                let change = updated.utf16.count - line.utf16.count
                let start = block.location + (self == .comment ? leading.utf16.count : 0)
                if caret >= start { caret = max(start, caret + change) }
            }
            replacement += updated
        }
        guard replacement != original else { return nil }
        let result = selection.length == 0 ? NSRange(location: caret, length: 0)
            : NSRange(location: block.location, length: replacement.utf16.count)
        return Edit(range: block, replacement: replacement, selection: result)
    }
}

extension CodeTextView {
    @objc func toggleComment(_ sender: Any?) { apply(.comment) }
    @objc func duplicateLines(_ sender: Any?) { apply(.duplicate) }
    @objc func moveLinesUp(_ sender: Any?) { apply(.up) }
    @objc func moveLinesDown(_ sender: Any?) { apply(.down) }
    @objc func shiftRight(_ sender: Any?) { apply(.indent) }
    @objc func shiftLeft(_ sender: Any?) { apply(.outdent) }

    func apply(_ command: LineCommand) {
        guard isEditable, !hasMarkedText(),
              let edit = command.edit(string as NSString, selection: selectedRange(), width: indentWidth) else { return }
        dismissCompletion()
        breakUndoCoalescing()
        insertText(edit.replacement, replacementRange: edit.range)
        breakUndoCoalescing()
        setSelectedRange(edit.selection)
        scrollRangeToVisible(edit.selection)
    }
}
