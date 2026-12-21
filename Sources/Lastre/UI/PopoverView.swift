import AppKit
import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct PopoverView: View {
    static let width: CGFloat = 360
    static let maxScreenFraction: CGFloat = 0.85

    let store: StoreOf<AppFeature>
    @State private var contentHeight: CGFloat = 400

    private var maxHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) * Self.maxScreenFraction
    }

    private var visibleSections: [SectionID] {
        SectionID.allCases.filter { store.state.shows($0) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(visibleSections) { id in
                    if id != visibleSections.first {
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
        // The popover opens with focus on its first control; without this, macOS rings it.
        .focusEffectDisabled()
        .frame(width: Self.width, height: min(contentHeight, maxHeight))
        .background(.ultraThinMaterial)
        .background { PopoverVisibility { store.send(.popoverVisibilityChanged($0)) } }
        .onAppear { store.send(.popoverVisibilityChanged(true)) }
        .onDisappear { store.send(.popoverVisibilityChanged(false)) }
    }

    @ViewBuilder
    private func section(_ id: SectionID) -> some View {
        switch id {
        case .header: HeaderSection(thermal: store.thermal)
        case .cpu: CPUSection(store: store.scope(state: \.cpu, action: \.cpu))
        case .gpu: GPUSection(store: store.scope(state: \.gpu, action: \.gpu))
        case .memory: MemorySection(store: store.scope(state: \.memory, action: \.memory))
        case .network: NetworkSection(store: store.scope(state: \.network, action: \.network))
        case .wifi: WiFiSection(store: store.scope(state: \.wifi, action: \.wifi))
        case .storage: StorageSection(store: store.scope(state: \.storage, action: \.storage))
        case .batteryThermal:
            BatteryThermalSection(store: store.scope(state: \.battery, action: \.battery), thermal: store.thermal)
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
                color: .teal,
                failureText: "Couldn't read usage from Codex"
            )
        case .footer: FooterSection()
        }
    }
}
