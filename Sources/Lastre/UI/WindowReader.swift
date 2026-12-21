import AppKit
import SwiftUI

/// Hands the window a view lives in to `onChange`, whenever it moves to one.
struct WindowReader: NSViewRepresentable {
    let onChange: @MainActor (NSWindow?) -> Void

    func makeNSView(context: Context) -> ReaderView {
        ReaderView(onChange: onChange)
    }

    func updateNSView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
    }

    @MainActor
    final class ReaderView: NSView {
        var onChange: @MainActor (NSWindow?) -> Void

        init(onChange: @escaping @MainActor (NSWindow?) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onChange(window)
        }
    }
}
