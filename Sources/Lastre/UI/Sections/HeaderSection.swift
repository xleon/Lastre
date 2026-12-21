import LastreCore
import SwiftUI

struct HeaderSection: View {
    let thermal: ThermalLevel
    @Environment(\.openSettings) private var openSettings

    private let info = SystemInfo.current()

    private static let uptimeFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        return formatter
    }()

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Lastre", systemImage: "waveform.path.ecg")
                    .font(.title3.bold())
                TimelineView(.everyMinute) { context in
                    Text(summary(at: context.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
            ThermalPill(level: thermal)
            Menu {
                Button("Settings") { AppActions.openSettings(openSettings) }
                Button("Activity Monitor") { AppActions.openActivityMonitor() }
                Divider()
                Button("Quit") { AppActions.quit() }
            } label: {
                Image(systemName: "line.3.horizontal")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .focusEffectDisabled()
            .fixedSize()
        }
    }

    private func summary(at now: Date) -> String {
        let memory = ByteCountFormatter.string(fromByteCount: Int64(info.physicalMemory), countStyle: .memory)
        let elapsed = max(0, now.timeIntervalSince(info.bootDate))
        let uptime = Self.uptimeFormatter.string(from: max(elapsed, 60)) ?? ""
        let upText = String(localized: "up \(uptime)")
        return [info.chipName, memory, upText].joined(separator: " · ")
    }
}
