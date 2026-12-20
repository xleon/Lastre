import AppKit
import SwiftUI

struct PopoverView: View {
    static let width: CGFloat = 360
    static let maxScreenFraction: CGFloat = 0.85

    @Environment(AppModel.self) private var model
    @State private var contentHeight: CGFloat = 400

    private var maxHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) * Self.maxScreenFraction
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(SectionID.allCases) { id in
                    if id != SectionID.allCases.first {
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
        .frame(width: Self.width, height: min(contentHeight, maxHeight))
        .background(.ultraThinMaterial)
        .background { PopoverVisibility(sampler: model.sampler) }
        .onAppear { model.sampler.isPopoverOpen = true }
        .onDisappear { model.sampler.isPopoverOpen = false }
    }

    @ViewBuilder
    private func section(_ id: SectionID) -> some View {
        switch id {
        case .header: HeaderSection()
        case .cpu: CPUSection()
        case .gpu: GPUSection()
        case .memory: MemorySection()
        case .network: NetworkSection()
        case .wifi: WiFiSection()
        case .storage: StorageSection()
        case .batteryThermal: BatteryThermalSection()
        case .topApps: TopAppsSection()
        case .power: PowerSection()
        case .developer: DeveloperSection()
        case .claude: ClaudeSection()
        case .footer: FooterSection()
        }
    }
}
