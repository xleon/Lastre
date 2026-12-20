import AppKit
import LastreCore
import SwiftUI

/// Reports whether the popover window is on screen to the sampler.
///
/// `onAppear`/`onDisappear` on `MenuBarExtra(.window)` content are not guaranteed on every
/// open and close, so the host window's occlusion state backs them.
struct PopoverVisibility: NSViewRepresentable {
    let sampler: Sampler

    func makeNSView(context: Context) -> TrackingView {
        TrackingView(sampler: sampler)
    }

    func updateNSView(_ view: TrackingView, context: Context) {}

    @MainActor
    final class TrackingView: NSView {
        private let sampler: Sampler
        private var observer: NSObjectProtocol?

        init(sampler: Sampler) {
            self.sampler = sampler
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            guard let window else {
                sampler.isPopoverOpen = false
                return
            }
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification,
                object: window,
                queue: .main
            ) { [weak self, weak window] _ in
                MainActor.assumeIsolated {
                    guard let self, let window else { return }
                    self.sampler.isPopoverOpen = window.occlusionState.contains(.visible)
                }
            }
            sampler.isPopoverOpen = window.occlusionState.contains(.visible)
        }
    }
}
