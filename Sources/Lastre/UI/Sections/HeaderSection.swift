import AppKit
import LastreCore
import SwiftUI

struct HeaderSection: View {
    let thermal: ThermalLevel
    var surface: PopoverSurface = .menu
    @Environment(\.openSettings) private var openSettings
    @State private var hostWindow: NSWindow?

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
            HStack(spacing: 0) {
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
            }
            .overlay {
                // In the pinned panel, the whole header up to the buttons is the handle to move it,
                // title, subtitle, thermal pill and margins included; only pin and menu keep their clicks.
                if surface == .panel { WindowDragArea().padding(.vertical, -10) }
            }
            pinButton
            Menu {
                Button { AppActions.openSettings(openSettings) } label: { Text("Settings", bundle: .module) }
                Button { AppActions.openActivityMonitor() } label: { Text("Activity Monitor", bundle: .module) }
                Divider()
                Button { AppActions.quit() } label: { Text("Quit", bundle: .module) }
            } label: {
                Image(systemName: "line.3.horizontal")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .background { WindowReader { hostWindow = $0 } }
    }

    /// Pins the content to a floating panel that doesn't close on outside clicks, or unpins it.
    private var pinButton: some View {
        let pinned = PinnedPanel.shared.isPinned
        return Button {
            if pinned {
                PinnedPanel.shared.unpin()
            } else {
                PinnedPanel.shared.pin(from: surface == .menu ? hostWindow : nil)
            }
        } label: {
            Image(systemName: pinned ? "pin.fill" : "pin")
                .foregroundStyle(pinned ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(pinned ? Text("Unpin", bundle: .module) : Text("Pin", bundle: .module))
        .accessibilityLabel(pinned ? Text("Unpin", bundle: .module) : Text("Pin", bundle: .module))
    }

    private func summary(at now: Date) -> String {
        let memory = ByteCountFormatter.string(fromByteCount: Int64(info.physicalMemory), countStyle: .memory)
        let elapsed = max(0, now.timeIntervalSince(info.bootDate))
        let uptime = Self.uptimeFormatter.string(from: max(elapsed, 60)) ?? ""
        let upText = String(localized: "up \(uptime)", bundle: .module)
        return [info.chipName, memory, upText].joined(separator: " · ")
    }
}
