import AppKit
import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct PopoverView: View {
    static let width: CGFloat = 360

    let store: StoreOf<AppFeature>
    var surface: PopoverSurface = .menu
    /// In the pinned panel, the room below the panel's top edge; the menu measures its own.
    var availableHeight: CGFloat?
    /// The room below the menu bar popover's top edge, on the screen where it opened.
    @State private var menuAvailableHeight: CGFloat?
    @State private var contentHeight: CGFloat = 400
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme

    private var maxHeight: CGFloat {
        availableHeight ?? menuAvailableHeight
            ?? (NSScreen.main?.visibleFrame.height ?? 800) - PinnedPanel.screenMargin
    }

    private var visibleSections: [SectionID] {
        SectionID.allCases.filter { store.state.shows($0) }
    }

    /// The header stays above the scroll view, always in sight: in the pinned panel it's the handle to
    /// move the window.
    private var showsHeader: Bool { visibleSections.first == .header }
    /// The footer stays below it, so Activity Monitor and Quit are always at hand.
    private var showsFooter: Bool { visibleSections.last == .footer }
    private var scrolledSections: [SectionID] { visibleSections.filter { $0 != .header && $0 != .footer } }

    var body: some View {
        VStack(spacing: 0) {
            if showsHeader {
                VStack(spacing: 0) {
                    section(.header)
                        .padding(.vertical, 10)
                    if !scrolledSections.isEmpty {
                        SectionDivider()
                    }
                }
                .padding(.horizontal, 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            }
            scrolledContent
            if showsFooter {
                VStack(spacing: 0) {
                    SectionDivider()
                    section(.footer)
                        .padding(.vertical, 10)
                }
                .padding(.horizontal, 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
            }
        }
        // The popover opens with focus on its first control; without this, macOS rings it.
        .focusEffectDisabled()
        .frame(width: Self.width, height: min(totalHeight, maxHeight))
        .overlay {
            DeletionConfirmation(store: store.scope(state: \.developer, action: \.developer))
        }
        .onChange(of: min(totalHeight, maxHeight)) {
            if surface == .panel { PinnedPanel.shared.contentHeightChanged() }
        }
        // In light mode the glass alone lets a dark desktop or window behind it turn the popover
        // gray, with too little contrast for the text: a white layer over it keeps it light.
        .background { if colorScheme == .light { Color.white.opacity(0.65) } }
        .background(.ultraThinMaterial)
        .background { PopoverVisibility { PinnedPanel.shared.visibilityChanged(surface, $0) } }
        .background {
            if surface == .menu {
                MenuWindowAnchor(height: min(totalHeight, maxHeight)) { menuAvailableHeight = $0 }
            }
        }
        .onAppear { PinnedPanel.shared.visibilityChanged(surface, true) }
        .onDisappear { PinnedPanel.shared.visibilityChanged(surface, false) }
    }

    private var totalHeight: CGFloat {
        (showsHeader ? headerHeight : 0) + contentHeight + (showsFooter ? footerHeight : 0)
    }

    private var scrolledContent: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(scrolledSections) { id in
                    if id != scrolledSections.first {
                        SectionDivider()
                    }
                    section(id)
                        .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // No scroll bar: a classic one (a mouse attached, "Show scroll bars: automatic") takes width
        // from the content, which changes its height, which takes the bar away again, flickering
        // between two widths. Scrolling still works with the trackpad or the wheel.
        .scrollIndicators(.never)
    }

    @ViewBuilder
    private func section(_ id: SectionID) -> some View {
        switch id {
        case .header: HeaderSection(thermal: store.thermal, surface: surface)
        case .cpu: CPUSection(store: store.scope(state: \.cpu, action: \.cpu))
        case .gpu: GPUSection(store: store.scope(state: \.gpu, action: \.gpu))
        case .memory: MemorySection(store: store.scope(state: \.memory, action: \.memory))
        case .network: NetworkSection(store: store.scope(state: \.network, action: \.network))
        case .wifi: WiFiSection(store: store.scope(state: \.wifi, action: \.wifi))
        case .storage: StorageSection(store: store.scope(state: \.storage, action: \.storage))
        case .disk: DiskSection(store: store.scope(state: \.disk, action: \.disk))
        case .battery: BatterySection(store: store.scope(state: \.battery, action: \.battery))
        case .topApps: TopAppsSection(store: store.scope(state: \.topApps, action: \.topApps))
        case .power: PowerSection(store: store.scope(state: \.power, action: \.power))
        case .developer: DeveloperSection(store: store.scope(state: \.developer, action: \.developer))
        case .claude:
            UsageSection(
                store: store.scope(state: \.claudeUsage, action: \.claudeUsage),
                title: "Claude",
                color: Color(red: 0.851, green: 0.467, blue: 0.341),
                failureText: "Couldn't read usage from Claude Code"
            )
        case .codex:
            UsageSection(
                store: store.scope(state: \.codexUsage, action: \.codexUsage),
                title: "Codex",
                color: .readableTeal,
                failureText: "Couldn't read usage from Codex"
            )
        case .footer: FooterSection()
        }
    }
}
