import AppKit
import SwiftUI

struct CodeEditor: NSViewRepresentable {
    let file: SourceFile
    let fontSize: CGFloat
    let indentWidth: Int
    let lineNumbers: Bool
    let automaticCompletion: Bool
    let isActive: Bool
    let palette: EditorPalette
    let navigation: EditorNavigation?
    let onPosition: (Int, Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> CodeEditorHost {
        let scroll = CompletionScrollView(frame: NSRect(x: 0, y: 0, width: 560, height: 320))
        let host = CodeEditorHost(scroll: scroll)
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.wantsLayer = true
        scroll.layer?.masksToBounds = true

        let editor = CodeTextView(usingTextLayoutManager: false)
        file.editor = editor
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
        editor.isAutomaticTextCompletionEnabled = false
        editor.completionHost = host
        editor.indentWidth = indentWidth
        editor.automaticCompletion = automaticCompletion
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 12, height: 19)
        editor.drawsBackground = true
        scroll.documentView = editor
        applyPalette(to: editor, scroll: scroll)

        let gutter = LineNumberRuler(scrollView: scroll, orientation: .verticalRuler)
        gutter.clientView = editor
        gutter.ruleThickness = 53
        scroll.verticalRulerView = gutter
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = lineNumbers

        context.coordinator.style(editor)
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        // SwiftUI can defer attaching the new editor while the tab bar animates.
        editor.onFirstAttach = { [weak coordinator = context.coordinator] view in
            coordinator?.focusWhenActive(view)
        }
        return host
    }

    func updateNSView(_ host: CodeEditorHost, context: Context) {
        let scroll = host.scroll
        let coordinator = context.coordinator
        let becameActive = isActive && !coordinator.parent.isActive
        let moved = navigation?.id != coordinator.parent.navigation?.id
        let themeChanged = palette != coordinator.parent.palette
        let indentationChanged = indentWidth != coordinator.parent.indentWidth
        coordinator.parent = self
        guard let editor = scroll.documentView as? CodeTextView else { return }
        if themeChanged { applyPalette(to: editor, scroll: scroll) }
        if !isActive || !automaticCompletion && editor.automaticCompletion { editor.dismissCompletion() }
        editor.automaticCompletion = automaticCompletion
        editor.indentWidth = indentWidth
        if scroll.rulersVisible != lineNumbers { scroll.rulersVisible = lineNumbers }
        let textChanged = !editor.string.utf8.elementsEqual(file.text.utf8)
        if themeChanged || indentationChanged || coordinator.fontSize != fontSize || textChanged {
            if textChanged { editor.string = file.text }
            coordinator.style(editor)
        }
        if becameActive || (moved && navigation != nil) { coordinator.focusWhenActive(editor) }
    }

    private func applyPalette(to editor: CodeTextView, scroll: NSScrollView) {
        editor.palette = palette
        scroll.backgroundColor = palette.editorBackground
        editor.backgroundColor = palette.editorBackground
        editor.insertionPointColor = palette.accentText
        editor.selectedTextAttributes = [.backgroundColor: palette.textSelection]
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        var fontSize: CGFloat = 0
        private var highlightTask: Task<Void, Never>?
        private var lastNavigationID: UUID?
        private let history = UndoManager()

        func undoManager(for view: NSTextView) -> UndoManager? { history }

        init(_ parent: CodeEditor) { self.parent = parent }

        fileprivate func focusWhenActive(_ editor: CodeTextView) {
            DispatchQueue.main.async { [weak self, weak editor] in
                guard let self, parent.isActive, let editor, let window = editor.window else { return }
                window.makeFirstResponder(editor)
                if let navigation = parent.navigation, navigation.id != lastNavigationID {
                    lastNavigationID = navigation.id
                    let range = navigation.position.caret(in: editor.string as NSString)
                    editor.setSelectedRange(range)
                    editor.scrollRangeToVisible(range)
                }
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
            editor.dismissCompletion()
            editor.needsDisplay = true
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
            let palette = parent.palette
            let font = NSFont.monospacedSystemFont(ofSize: newSize, weight: .regular)
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 4
            paragraph.defaultTabInterval = font.maximumAdvancement.width * CGFloat(parent.indentWidth)
            paragraph.tabStops = []
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: palette.editorText, .paragraphStyle: paragraph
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
                    let color = Syntax.color(for: token, palette: palette)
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

    static func color(for token: NSTextCheckingResult, palette: EditorPalette) -> NSColor {
        if token.range(at: 1).location != NSNotFound { return palette.comment }
        if token.range(at: 2).location != NSNotFound { return palette.string }
        if token.range(at: 3).location != NSNotFound { return palette.directive }
        if token.range(at: 4).location != NSNotFound { return palette.keyword }
        if token.range(at: 5).location != NSNotFound { return palette.number }
        return palette.symbol
    }
}

final class CodeTextView: NSTextView {
    var onFirstAttach: ((CodeTextView) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        onFirstAttach?(self)
        onFirstAttach = nil
    }

    var palette = EditorPalette(theme: .light, system: .light)
    var indentWidth = 4
    var automaticCompletion = true
    weak var completionHost: CodeEditorHost?

    private var pendingCompletion: Task<Void, Never>?
    private var suggestion: CppCompletion?
    private var selectedSuggestion = 0

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        let selection = selectedRange()
        guard selection.length == 0, let layout = layoutManager, let container = textContainer,
              let length = textStorage?.length, selection.location <= length else { return }
        let fragment: NSRect
        if selection.location == length && layout.extraLineFragmentTextContainer === container {
            fragment = layout.extraLineFragmentRect
        } else {
            guard length > 0 else { return }
            let glyph = layout.glyphIndexForCharacter(at: min(selection.location, length - 1))
            fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }
        let stripe = NSRect(x: 0, y: fragment.minY + textContainerOrigin.y,
                            width: bounds.width, height: fragment.height)
        palette.currentLine.setFill()
        rect.intersection(stripe).fill()
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.option, .command, .control, .shift])
        if event.keyCode == 53, modifiers == .option {
            complete(nil)
            return
        }
        if let suggestion, modifiers.isEmpty {
            switch event.keyCode {
            case 125, 126:
                let delta = event.keyCode == 125 ? 1 : -1
                selectedSuggestion = (selectedSuggestion + delta + suggestion.candidates.count) % suggestion.candidates.count
                showSuggestion()
                return
            case 36, 48, 76:
                acceptSuggestion(selectedSuggestion)
                return
            case 53:
                dismissCompletion()
                return
            default: break
            }
        }
        dismissCompletion()
        super.keyDown(with: event)
    }

    override func insertText(_ input: Any, replacementRange: NSRange) {
        super.insertText(input, replacementRange: replacementRange)
        guard automaticCompletion, !hasMarkedText(), let text = input as? String, text.count == 1,
              text == ":" || text == "_" || text.allSatisfy({ $0.isLetter || $0.isNumber }) else { return }
        pendingCompletion?.cancel()
        let caret = selectedRange()
        pendingCompletion = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(145))
            guard !Task.isCancelled, let self, selectedRange() == caret, window?.firstResponder === self else { return }
            queryCompletion(manually: false)
        }
    }

    override func complete(_ sender: Any?) {
        queryCompletion(manually: true)
    }

    override func resignFirstResponder() -> Bool {
        dismissCompletion()
        return super.resignFirstResponder()
    }

    func dismissCompletion() {
        pendingCompletion?.cancel()
        pendingCompletion = nil
        if suggestion != nil {
            suggestion = nil
            completionHost?.hideCompletion()
        }
    }

    private func queryCompletion(manually: Bool) {
        dismissCompletion()
        let range = selectedRange()
        guard !hasMarkedText(), range.length == 0,
              let result = CppCompletionModel.shared.suggest(in: string as NSString, caret: range.location, manually: manually),
              let host = completionHost else { return }
        let capacity = min(7, max(2, Int((host.bounds.height - 28) / 23)))
        suggestion = CppCompletion(replacementRange: result.replacementRange,
                                   candidates: Array(result.candidates.prefix(capacity)))
        selectedSuggestion = 0
        showSuggestion()
    }

    private func showSuggestion() {
        guard let suggestion, let host = completionHost, let window else { return }
        let point = NSRange(location: suggestion.replacementRange.location, length: 0)
        let anchor = host.convert(window.convertFromScreen(firstRect(forCharacterRange: point, actualRange: nil)), from: nil)
        host.show(candidates: suggestion.candidates, selected: selectedSuggestion, beside: anchor, palette: palette) {
            [weak self] index in self?.acceptSuggestion(index)
        }
    }

    private func acceptSuggestion(_ index: Int) {
        guard let suggestion, suggestion.candidates.indices.contains(index) else { return }
        let word = suggestion.candidates[index]
        dismissCompletion()
        super.insertText(word, replacementRange: suggestion.replacementRange)
    }

    override func insertBacktab(_ sender: Any?) { apply(.outdent) }

    override func insertTab(_ sender: Any?) {
        if selectedRange().length > 0 {
            apply(.indent)
            return
        }
        insertText(String(repeating: " ", count: indentWidth), replacementRange: selectedRange())
    }

    override func insertNewline(_ sender: Any?) {
        let range = selectedRange()
        let source = string as NSString
        let line = source.lineRange(for: NSRange(location: range.location, length: 0))
        let before = source.substring(with: NSRange(location: line.location, length: range.location - line.location))
        let indent = String(before.prefix { $0 == " " || $0 == "\t" })
        let extra = before.trimmingCharacters(in: .whitespaces).hasSuffix("{")
            ? String(repeating: " ", count: indentWidth) : ""
        let currentLine = source.substring(with: line)
        let newline = currentLine.last.flatMap { $0.isNewline ? String($0) : nil }
            ?? (source.contains("\r\n") ? "\r\n" : "\n")
        insertText(newline + indent + extra, replacementRange: range)
    }
}

private final class LineNumberRuler: NSRulerView {
    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let editor = clientView as? CodeTextView,
              let layout = editor.layoutManager, let container = editor.textContainer,
              let clip = scrollView?.contentView else { return }
        editor.palette.editorBackground.setFill()
        bounds.intersection(rect).fill()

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
                .font: font, .foregroundColor: character == selectedLine ? editor.palette.accentText : editor.palette.secondaryText
            ]
            let size = label.size(withAttributes: attributes)
            let point = convert(NSPoint(x: 0, y: fragment.minY + origin.y), from: editor)
            if character == selectedLine {
                editor.palette.accentText.setFill()
                NSRect(x: ruleThickness - 2, y: point.y + 2, width: 2, height: max(0, fragment.height - 4)).fill()
            }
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
