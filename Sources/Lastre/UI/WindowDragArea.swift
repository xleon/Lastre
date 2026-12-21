import AppKit
import SwiftUI

/// Drags its window when pressed, by handing the press to `performDrag(with:)`.
///
/// It deliberately does not use `mouseDownCanMoveWindow` or `isMovableByWindowBackground`: those
/// make AppKit recompute the window's draggable regions from SwiftUI's hit testing on every display
/// cycle, which loops at full CPU and ends in an exception.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        /// The first press drags too, without a click first to bring the panel to the front.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
