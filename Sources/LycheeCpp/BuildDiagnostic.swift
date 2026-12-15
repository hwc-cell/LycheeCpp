import Foundation

struct BuildDiagnostic: Identifiable {
    enum Severity: String {
        case error, warning, note

        var label: String {
            switch self {
            case .error: "错误"
            case .warning: "警告"
            case .note: "提示"
            }
        }
    }

    struct Location: Equatable {
        let url: URL
        let position: EditorPosition
    }

    let id = UUID()
    let severity: Severity
    let message: String
    let location: Location?

    private static let located = try! NSRegularExpression(
        pattern: #"^(.+?):([0-9]+):([0-9]+): (fatal error|error|warning|note): (.+)$"#
    )
    private static let unlocated = try! NSRegularExpression(
        pattern: #"^(?:clang\+\+|clang|ld): (fatal error|error|warning|note): (.+)$"#
    )

    init?(line: String, directory: URL) {
        let text = line as NSString
        let range = NSRange(location: 0, length: text.length)
        if let match = Self.located.firstMatch(in: line, range: range),
           let row = Int(text.substring(with: match.range(at: 2))), row > 0,
           let column = Int(text.substring(with: match.range(at: 3))), column > 0 {
            let path = text.substring(with: match.range(at: 1))
            let url = URL(fileURLWithPath: path, relativeTo: directory).standardizedFileURL
            severity = Self.severity(text.substring(with: match.range(at: 4)))
            message = text.substring(with: match.range(at: 5))
            location = Location(url: url, position: EditorPosition(line: row, column: column, columnUnit: .utf8Byte))
        } else if let match = Self.unlocated.firstMatch(in: line, range: range) {
            severity = Self.severity(text.substring(with: match.range(at: 1)))
            message = text.substring(with: match.range(at: 2))
            location = nil
        } else {
            return nil
        }
    }

    private static func severity(_ spelling: String) -> Severity {
        Severity(rawValue: spelling) ?? .error
    }
}

struct BuildDiagnosticBuffer {
    private var pending = Data()

    mutating func read(_ bytes: Data, directory: URL, endOfStream: Bool = false) -> [BuildDiagnostic] {
        pending.append(bytes)
        let end = endOfStream ? pending.endIndex : pending.lastIndex(of: 0x0A).map { pending.index(after: $0) }
        guard let end else { return [] }
        let complete = String(decoding: pending[..<end], as: UTF8.self)
        pending = Data(pending[end...])
        return complete.split(whereSeparator: \.isNewline).compactMap {
            BuildDiagnostic(line: String($0), directory: directory)
        }
    }
}

/// Offer a single undoable edit only at locations Clang marked undeclared.
struct StreamFix {
    let range: NSRange
    let replacement: String
    let names: String

    init?(source: String, url: URL, diagnostics: [BuildDiagnostic]) {
        guard source.range(of: #"(?m)^\s*#\s*include\s*<iostream>"#, options: .regularExpression) != nil else { return nil }
        let text = source as NSString
        let sourceURL = url.resolvingSymlinksInPath()
        var references: [Int: String] = [:]
        for diagnostic in diagnostics where diagnostic.severity == .error {
            guard let location = diagnostic.location,
                  let name = ["cin", "cout"].first(where: {
                      diagnostic.message.hasPrefix("use of undeclared identifier '\($0)'")
                  }),
                  location.url.resolvingSymlinksInPath() == sourceURL else { continue }
            let offset = location.position.caret(in: text).location
            let token = NSRange(location: offset, length: name.utf16.count)
            guard NSMaxRange(token) <= text.length, text.substring(with: token) == name else { continue }
            references[offset] = name
        }

        let offsets = references.keys.sorted()
        guard let first = offsets.first, let last = offsets.last, let lastName = references[last] else { return nil }
        range = NSRange(location: first, length: last + lastName.utf16.count - first)
        let edit = NSMutableString(string: text.substring(with: range))
        for offset in offsets.reversed() { edit.insert("std::", at: offset - first) }
        replacement = edit as String
        names = Set(references.values).sorted().joined(separator: "、")
    }
}
