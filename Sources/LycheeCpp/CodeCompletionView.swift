import AppKit
import SwiftUI

final class CodeEditorHost: NSView {
    let scroll: NSScrollView
    private var suggestionsView: NSHostingView<CompletionMenu>?

    init(scroll: NSScrollView) {
        self.scroll = scroll
        super.init(frame: scroll.frame)
        scroll.frame = bounds
        scroll.autoresizingMask = [.width, .height]
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { nil }

    func show(candidates: [String], selected: Int, beside anchor: NSRect,
              palette: EditorPalette, commit: @escaping (Int) -> Void) {
        let contents = CompletionMenu(candidates: candidates, selected: selected, palette: palette, commit: commit)
        let dropdown: NSHostingView<CompletionMenu>
        if let suggestionsView {
            dropdown = suggestionsView
            dropdown.rootView = contents
        } else {
            dropdown = NSHostingView(rootView: contents)
            dropdown.sizingOptions = []
            addSubview(dropdown, positioned: .above, relativeTo: scroll)
            suggestionsView = dropdown
        }
        let width = min(248, bounds.width - 12)
        let height = dropdown.fittingSize.height
        let x = max(6, min(anchor.minX, bounds.width - width - 6))
        let below = anchor.minY - height - 3
        let y = max(4, min(below >= 4 ? below : anchor.maxY + 3, bounds.height - height - 4))
        dropdown.frame = NSRect(x: x, y: y, width: width, height: height)
    }

    func hideCompletion() {
        suggestionsView?.removeFromSuperview()
        suggestionsView = nil
    }

    override func setFrameSize(_ newSize: NSSize) {
        if frame.size != newSize { (scroll.documentView as? CodeTextView)?.dismissCompletion() }
        super.setFrameSize(newSize)
    }
}

private struct CompletionMenu: View {
    let candidates: [String]
    let selected: Int
    let palette: EditorPalette
    let commit: (Int) -> Void

    var body: some View {
        VStack(spacing: 2) {
            ForEach(candidates.indices, id: \.self) { index in
                Button { commit(index) } label: {
                    Text(verbatim: candidates[index])
                        .font(.system(size: 12, design: .monospaced))
                        .lineLimit(1)
                        .foregroundStyle(index == selected ? palette.accent : palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 7).frame(height: 21)
                        .background(index == selected ? palette.selected : .clear, in: .rect(cornerRadius: 4))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityAddTraits(index == selected ? .isSelected : [])
            }

            Text("↑ ↓ 选择 · Tab 接受")
                .font(.system(size: 10))
                .foregroundStyle(palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 7).frame(height: 17)
                .accessibilityHidden(true)
        }
        .padding(4)
        .fixedSize(horizontal: false, vertical: true)
        .background(palette.panel, in: .rect(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(palette.border).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("代码补全建议")
    }
}

final class CompletionScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        (documentView as? CodeTextView)?.dismissCompletion()
        super.scrollWheel(with: event)
    }
}
