import AppKit
import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// Which window is showing the popover content.
enum PopoverSurface {
    /// The `MenuBarExtra` window, which closes on any click outside it.
    case menu
    /// The pinned panel, which stays on screen until it's unpinned.
    case panel
}

/// The popover content can be pinned to the screen: it moves into a floating panel that doesn't
/// close on outside clicks. Both windows show the same `PopoverView`; the store sees the popover as
/// open while either of them is visible.
@MainActor @Observable
final class PinnedPanel {
    static let shared = PinnedPanel()

    private static let pinnedKey = "popoverPinned"
    private static let frameName = "PinnedPanel"

    private(set) var isPinned = false
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var visible: Set<PopoverSurface> = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// The menu popover's window, which `MenuWindowAnchor` registers. Kept transparent while pinned,
    /// so the menu bar icon can bring the panel forward without the popover flashing first.
    @ObservationIgnored private weak var menuWindow: NSWindow?
    private static let screenMargin: CGFloat = 8
    @ObservationIgnored private var store: StoreOf<AppFeature> { LastreApp.store }

    private init() {}

    /// Pins again at launch if the panel was pinned when the app quit.
    func restore() {
        if UserDefaults.standard.bool(forKey: Self.pinnedKey) { pin(from: nil) }
    }

    /// Pins the content, opening the panel where `sourceWindow` (the menu popover) is and closing that.
    func pin(from sourceWindow: NSWindow?) {
        let panel = panel ?? makePanel()
        self.panel = panel
        if let sourceWindow {
            panel.setFrameTopLeftPoint(NSPoint(x: sourceWindow.frame.minX, y: sourceWindow.frame.maxY))
            sourceWindow.orderOut(nil)
            sourceWindow.alphaValue = 0
        } else if !panel.setFrameUsingName(Self.frameName) {
            panel.center()
        }
        fit()
        panel.orderFrontRegardless()
        isPinned = true
        UserDefaults.standard.set(true, forKey: Self.pinnedKey)
    }

    func unpin() {
        panel?.orderOut(nil)
        menuWindow?.alphaValue = 1
        isPinned = false
        UserDefaults.standard.set(false, forKey: Self.pinnedKey)
        visibilityChanged(.panel, false)
    }

    func registerMenuWindow(_ window: NSWindow) {
        menuWindow = window
        window.alphaValue = isPinned ? 0 : 1
    }

    /// The menu bar icon opened the popover. While pinned, the content is already on screen in the
    /// panel: close the popover and bring the panel forward instead, so it's never shown twice.
    /// Returns whether it did.
    func menuWindowShown(_ window: NSWindow) -> Bool {
        guard isPinned, let panel else { return false }
        window.alphaValue = 0
        window.orderOut(nil)
        panel.orderFrontRegardless()
        return true
    }

    /// Both windows report here; the store gets one "open" flag for the two of them.
    func visibilityChanged(_ surface: PopoverSurface, _ isVisible: Bool) {
        if isVisible { visible.insert(surface) } else { visible.remove(surface) }
        store.send(.popoverVisibilityChanged(!visible.isEmpty))
    }

    private func makePanel() -> NSPanel {
        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: PopoverView.width, height: 400),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.setFrameAutosaveName(Self.frameName)
        // The window reaches from its top edge down to the bottom of the screen, so it never has
        // to follow the content: the content sizes itself inside it, exactly as in the menu popover,
        // and the transparent rest lets clicks through. Moved or dragged to another screen, it
        // stretches to that screen's bottom again.
        for name in [NSWindow.didMoveNotification, NSWindow.didChangeScreenNotification] {
            observers.append(NotificationCenter.default.addObserver(
                forName: name, object: panel, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleFit() }
            })
        }

        let content = PinnedContent(store: store)
        let host = NSHostingController(rootView: content)
        // The window's size is set here, never from the content: a window that follows its
        // content while the content measures itself against the window loops in layout.
        host.sizingOptions = []
        panel.contentViewController = host
        return panel
    }

    /// The content's height changed: the window's shadow follows the visible content's outline.
    func contentHeightChanged() {
        DispatchQueue.main.async { [weak self] in self?.panel?.invalidateShadow() }
    }

    private var fitScheduled = false

    /// Fits on the next run loop turn: after a drag ends, and never in the middle of a layout.
    private func scheduleFit() {
        guard !fitScheduled else { return }
        fitScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.fitScheduled = false
            self?.fit()
        }
    }

    /// Keeps the top edge where it is (inside the screen) and reaches down to the screen's bottom.
    private func fit() {
        guard let panel, let area = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let top = min(panel.frame.maxY, area.maxY)
        let height = max(top - area.minY - Self.screenMargin, 100)
        let frame = NSRect(x: panel.frame.minX, y: top - height, width: PopoverView.width, height: height)
        guard !NSEqualRects(frame.integral, panel.frame.integral) else { return }
        panel.setFrame(frame, display: true)
    }
}

/// The popover content at the top of the pinned panel, as tall as it needs up to the window's height.
private struct PinnedContent: View {
    let store: StoreOf<AppFeature>
    @State private var available: CGFloat = 0

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { available = $0 }
            .overlay(alignment: .top) {
                if available > 0 {
                    PopoverView(store: store, surface: .panel, availableHeight: available)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
    }
}

/// A borderless panel that can still take key focus, so its buttons and menus behave as usual.
private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

