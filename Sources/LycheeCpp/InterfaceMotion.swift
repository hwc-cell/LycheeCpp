import SwiftUI

/// Short, interruptible transitions shared by the editor and its auxiliary panes.
struct InterfaceMotion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var reduced

    var pane: Animation? { reduced ? nil : .smooth(duration: 0.24) }
    var feedback: Animation? { reduced ? nil : .easeOut(duration: 0.14) }
    var press: Animation? { reduced ? nil : .snappy(duration: 0.16, extraBounce: 0) }
    var symbol: ContentTransition { reduced ? .identity : .symbolEffect(.replace) }

    func slide(from edge: Edge) -> AnyTransition {
        reduced ? .identity : .move(edge: edge).combined(with: .opacity)
    }

    func fileInsertion(inSidebar: Bool) -> AnyTransition {
        guard !reduced else { return .identity }
        let offset = inSidebar ? AnyTransition.offset(y: -7) : .offset(x: 14)
        return offset.combined(with: .opacity)
    }

    var detail: AnyTransition {
        reduced ? .identity : .opacity.combined(with: .offset(y: 5))
    }

    func pressedScale(_ pressed: Bool) -> CGFloat {
        pressed && !reduced ? 0.92 : 1
    }
}
