import AppKit
import SwiftUI

enum EditorPalette {
    static let canvas = NSColor(srgbRed: 0.090, green: 0.082, blue: 0.133, alpha: 1)
    static let text = NSColor(srgbRed: 0.91, green: 0.89, blue: 0.96, alpha: 1)
    static let muted = NSColor(srgbRed: 0.60, green: 0.57, blue: 0.70, alpha: 1)
    static let accent = NSColor(srgbRed: 0.79, green: 0.68, blue: 1, alpha: 1)
}

struct CodeEditor: NSViewRepresentable {
    let file: SourceFile
    let fontSize: CGFloat
    let isActive: Bool
    let onPosition: (Int, Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 560, height: 320))
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = EditorPalette.canvas
        scroll.wantsLayer = true
        scroll.layer?.masksToBounds = true

        let editor = CodeTextView(usingTextLayoutManager: false)
        editor.frame = scroll.contentView.bounds
        editor.string = file.text
        editor.setAccessibilityLabel("C++ 代码编辑器")
        editor.delegate = context.coordinator
        editor.isRichText = false
        editor.importsGraphics = false
        editor.allowsUndo = true
        editor.usesFindPanel = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 15, height: 18)
        editor.drawsBackground = true
        editor.backgroundColor = EditorPalette.canvas
        editor.textColor = EditorPalette.text
        editor.insertionPointColor = EditorPalette.accent
        editor.selectedTextAttributes = [.backgroundColor: NSColor(srgbRed: 0.29, green: 0.23, blue: 0.46, alpha: 1)]
        scroll.documentView = editor

        let gutter = LineNumberRuler(scrollView: scroll, orientation: .verticalRuler)
        gutter.clientView = editor
        gutter.ruleThickness = 49
        scroll.verticalRulerView = gutter
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true

        context.coordinator.style(editor)
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        context.coordinator.focusWhenActive(editor)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        let becameActive = isActive && !coordinator.parent.isActive
        coordinator.parent = self
        guard let editor = scroll.documentView as? CodeTextView else { return }
        if coordinator.fontSize != fontSize || editor.string != file.text {
            if editor.string != file.text { editor.string = file.text }
            coordinator.style(editor)
        }
        if becameActive { coordinator.focusWhenActive(editor) }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        var fontSize: CGFloat = 0
        private var highlightTask: Task<Void, Never>?

        init(_ parent: CodeEditor) { self.parent = parent }

        fileprivate func focusWhenActive(_ editor: CodeTextView) {
            DispatchQueue.main.async { [weak self, weak editor] in
                guard let self, parent.isActive, let editor, let window = editor.window else { return }
                window.makeFirstResponder(editor)
                reportPosition(editor)
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? CodeTextView else { return }
            parent.file.text = editor.string
            editor.enclosingScrollView?.verticalRulerView?.needsDisplay = true
            highlightTask?.cancel()
            highlightTask = Task { [weak self, weak editor] in
                try? await Task.sleep(for: .milliseconds(75))
                guard !Task.isCancelled, let editor else { return }
                self?.style(editor)
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let editor = notification.object as? CodeTextView else { return }
            reportPosition(editor)
        }

        private func reportPosition(_ editor: CodeTextView) {
            let string = editor.string as NSString
            let offset = min(string.length, editor.selectedRange().location)
            let before = string.substring(to: offset)
            let lines = before.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            parent.onPosition(max(1, lines.count), (lines.last?.count ?? 0) + 1)
            editor.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }

        fileprivate func style(_ editor: CodeTextView) {
            guard let storage = editor.textStorage, !editor.hasMarkedText() else { return }
            let newSize = parent.fontSize
            let font = NSFont.monospacedSystemFont(ofSize: newSize, weight: .regular)
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 4
            paragraph.defaultTabInterval = font.maximumAdvancement.width * 4
            paragraph.tabStops = []
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: EditorPalette.text, .paragraphStyle: paragraph
            ]
            if fontSize != newSize {
                editor.font = font
                fontSize = newSize
            }
            editor.typingAttributes = attributes
            let range = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.setAttributes(attributes, range: range)
            if storage.length <= 250_000 {
                let source = storage.string
                for token in Syntax.pattern.matches(in: source, range: range) {
                    let color = Syntax.color(for: token)
                    storage.addAttribute(.foregroundColor, value: color, range: token.range)
                }
            }
            storage.endEditing()
            editor.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }
    }
}

private enum Syntax {
    static let pattern = try! NSRegularExpression(pattern:
        #"(?m)(//[^\r\n]*|/\*[\s\S]*?\*/)|("(?:\\.|[^"\\\r\n])*"|'(?:\\.|[^'\\\r\n])*')|(^[\t ]*#[^\r\n]*)|\b(alignas|auto|bool|break|case|catch|char|class|concept|const|constexpr|continue|default|delete|do|double|else|enum|explicit|extern|float|for|friend|if|inline|int|long|namespace|new|noexcept|nullptr|operator|private|protected|public|requires|return|short|signed|static|struct|switch|template|this|throw|try|typedef|typename|union|unsigned|using|virtual|void|volatile|while)\b|\b(true|false|0[xX][0-9a-fA-F]+|\d+(?:\.\d+)?)\b|\b(std|size_t|string|vector|array|cout|cin|cerr|endl)\b"#
    )

    static func color(for token: NSTextCheckingResult) -> NSColor {
        if token.range(at: 1).location != NSNotFound { return EditorPalette.muted }
        if token.range(at: 2).location != NSNotFound { return NSColor(srgbRed: 0.68, green: 0.89, blue: 0.72, alpha: 1) }
        if token.range(at: 3).location != NSNotFound { return NSColor(srgbRed: 0.99, green: 0.68, blue: 0.76, alpha: 1) }
        if token.range(at: 4).location != NSNotFound { return EditorPalette.accent }
        if token.range(at: 5).location != NSNotFound { return NSColor(srgbRed: 1, green: 0.77, blue: 0.55, alpha: 1) }
        return NSColor(srgbRed: 0.60, green: 0.79, blue: 1, alpha: 1)
    }
}

private final class CodeTextView: NSTextView {
    override func insertTab(_ sender: Any?) {
        insertText("    ", replacementRange: selectedRange())
    }

    override func insertNewline(_ sender: Any?) {
        let range = selectedRange()
        let source = string as NSString
        let line = source.lineRange(for: NSRange(location: range.location, length: 0))
        let before = source.substring(with: NSRange(location: line.location, length: range.location - line.location))
        let indent = String(before.prefix { $0 == " " || $0 == "\t" })
        let extra = before.trimmingCharacters(in: .whitespaces).hasSuffix("{") ? "    " : ""
        insertText("\n" + indent + extra, replacementRange: range)
    }
}

private final class LineNumberRuler: NSRulerView {
    override func drawHashMarksAndLabels(in rect: NSRect) {
        EditorPalette.canvas.setFill()
        bounds.intersection(rect).fill()
        guard let editor = clientView as? NSTextView,
              let layout = editor.layoutManager, let container = editor.textContainer,
              let clip = scrollView?.contentView else { return }

        let origin = editor.textContainerOrigin
        let source = editor.string as NSString
        let visible = editor.convert(clip.bounds, from: clip).offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = layout.glyphRange(forBoundingRect: visible, in: container)
        let firstCharacter = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil).location
        let selected = min(source.length, editor.selectedRange().location)
        let selectedLine = source.lineRange(for: NSRange(location: selected, length: 0)).location
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        let firstLine = source.lineRange(for: NSRange(location: firstCharacter, length: 0)).location
        var number = source.substring(to: firstLine).reduce(into: 1) { count, character in
            if character.isNewline { count += 1 }
        }

        func drawNumber(at fragment: NSRect, character: Int) {
            let label = String(number) as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: character == selectedLine ? EditorPalette.accent : EditorPalette.muted
            ]
            let size = label.size(withAttributes: attributes)
            let point = convert(NSPoint(x: 0, y: fragment.minY + origin.y), from: editor)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 11,
                                   y: point.y + (fragment.height - size.height) / 2 - 1),
                       withAttributes: attributes)
        }

        layout.enumerateLineFragments(forGlyphRange: glyphs) { fragment, _, _, range, _ in
            let character = layout.characterIndexForGlyph(at: range.location)
            if character == source.lineRange(for: NSRange(location: character, length: 0)).location {
                drawNumber(at: fragment, character: character)
                number += 1
            } else if range.location == glyphs.location {
                number += 1
            }
        }
        if layout.extraLineFragmentTextContainer === container {
            drawNumber(at: layout.extraLineFragmentRect, character: source.length)
        }
    }
}
