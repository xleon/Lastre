import AppKit
import SwiftUI

/// Keeps the menu bar popover's window as tall as its content and hanging from the menu bar.
///
/// The `MenuBarExtra` window follows its content on its own, but not reliably: it resizes from its
/// bottom edge, so a section that opens or closes at once moves its top away from the menu bar,
/// and after growing to the maximum height it can stay that tall when the content shrinks, leaving
/// the content centered with a gap above it. This sets the frame itself whenever the content's
/// height changes: the top edge where the system put it when the popover opened, the height of
/// the content. It also reports how much room there is from that edge down to the bottom of the
/// screen, which limits the content's height. While the content is pinned, it hands the window to
/// `PinnedPanel`, which closes it and brings the pinned panel forward instead.
struct MenuWindowAnchor: NSViewRepresentable {
    let height: CGFloat
    let onAvailableHeight: (CGFloat) -> Void

    func makeNSView(context: Context) -> AnchorView { AnchorView() }

    func updateNSView(_ view: AnchorView, context: Context) {
        view.onAvailableHeight = onAvailableHeight
        view.height = height
    }

    @MainActor
    final class AnchorView: NSView {
        var height: CGFloat = 0 {
            didSet { if abs(height - oldValue) > 0.5 { scheduleFit() } }
        }

        var onAvailableHeight: (CGFloat) -> Void = { _ in }
        private var availableHeight: CGFloat?
        private var top: CGFloat?
        private var observer: NSObjectProtocol?
        private var keyObserver: NSObjectProtocol?
        private var fitScheduled = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            for observer in [observer, keyObserver].compactMap({ $0 }) {
                NotificationCenter.default.removeObserver(observer)
            }
            observer = nil
            keyObserver = nil
            top = nil
            guard let window else { return }
            PinnedPanel.shared.registerMenuWindow(window)
            // The popover takes key focus when the icon opens it. While pinned it's transparent, which
            // may keep it from ever counting as visible, so this, not the occlusion change, is the
            // signal that it opened.
            keyObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
            ) { [weak window] _ in
                MainActor.assumeIsolated {
                    if let window { _ = PinnedPanel.shared.menuWindowShown(window) }
                }
            }
            // Shown again: the system has just placed it under the menu bar, so that's the top.
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window else { return }
                    if window.occlusionState.contains(.visible), PinnedPanel.shared.menuWindowShown(window) { return }
                    self.top = window.occlusionState.contains(.visible) ? window.frame.maxY : nil
                    self.scheduleFit()
                }
            }
        }

        /// Fits on the next run loop turn, never in the middle of a layout, and once more after the
        /// system's own resize animation would have ended, in case it put back a stale size.
        private func scheduleFit() {
            guard !fitScheduled else { return }
            fitScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.fitScheduled = false
                self.fit()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.fit() }
            }
        }

        private func fit() {
            guard let window, window.isVisible, height > 0 else { return }
            let top = self.top ?? window.frame.maxY
            self.top = top
            reportAvailableHeight(below: top, in: window)
            let frame = NSRect(x: window.frame.minX, y: top - height, width: window.frame.width, height: height)
            guard abs(frame.maxY - window.frame.maxY) > 0.5 || abs(frame.height - window.frame.height) > 0.5
            else { return }
            window.setFrame(frame, display: true)
        }

        private func reportAvailableHeight(below top: CGFloat, in window: NSWindow) {
            guard let area = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
            let available = max(top - area.minY - PinnedPanel.screenMargin, 100)
            guard abs(available - (availableHeight ?? 0)) > 0.5 else { return }
            availableHeight = available
            onAvailableHeight(available)
        }
    }
}
