import Foundation

struct EditorPosition: Equatable {
    enum ColumnUnit {
        case character, utf8Byte
    }

    let line: Int
    let column: Int
    var columnUnit: ColumnUnit = .character

    init(line: Int, column: Int = 1, columnUnit: ColumnUnit = .character) {
        self.line = line
        self.column = column
        self.columnUnit = columnUnit
    }

    init?(location: String) {
        let fields = location.split(separator: ":", omittingEmptySubsequences: false)
        guard let line = fields.first.flatMap({ Int($0.trimmingCharacters(in: .whitespaces)) }),
              line > 0 else { return nil }
        if fields.count == 1 {
            self.init(line: line)
        } else {
            guard fields.count == 2,
                  let column = Int(fields[1].trimmingCharacters(in: .whitespaces)),
                  column > 0 else { return nil }
            self.init(line: line, column: column)
        }
    }

    func caret(in text: NSString) -> NSRange {
        var start = 0
        for _ in 1..<max(1, line) {
            guard start < text.length else { break }
            start = NSMaxRange(text.lineRange(for: NSRange(location: start, length: 0)))
        }
        var contentsEnd = start
        text.getLineStart(nil, end: nil, contentsEnd: &contentsEnd, for: NSRange(location: start, length: 0))
        let contents = text.substring(with: NSRange(location: start, length: contentsEnd - start))
        var offset = start
        var remaining = max(0, column - 1)
        for character in contents {
            let width = columnUnit == .utf8Byte ? String(character).utf8.count : 1
            guard remaining >= width else { break }
            remaining -= width
            offset += String(character).utf16.count
        }
        return NSRange(location: offset, length: 0)
    }
}

struct EditorNavigation: Identifiable {
    let id = UUID()
    let fileID: UUID
    let position: EditorPosition
}
