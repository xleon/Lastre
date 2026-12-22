import AppKit
import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

struct WiFiSection: View {
    @Bindable var store: StoreOf<WiFiFeature>
    @Environment(\.openURL) private var openURL

    var body: some View {
        if store.hasInterface {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.snappy) { _ = store.send(.setExpanded(!store.isExpanded)) }
                } label: {
                    summary.contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if store.isExpanded {
                    detail.transition(.opacity)
                }
            }
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            Image(systemName: "wifi")
                .font(.system(size: 16))
                .foregroundStyle(store.snapshot?.isAssociated == false ? .readableRed : .readableGreen)
            Text("Wi-Fi", bundle: .lastre)
                .font(.headline)
            status
            Spacer(minLength: 0)
            if store.snapshot?.isAssociated == true {
                // The chart gives up width before the status text wraps.
                SparklineChart(primary: store.history.values, tint: .readableGreen, yDomain: 0...100)
                    .frame(minWidth: 40, maxWidth: 120, minHeight: 28, maxHeight: 28)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(store.isExpanded ? 90 : 0))
        }
    }

    @ViewBuilder
    private var status: some View {
        if let snapshot = store.snapshot {
            if !snapshot.powerOn {
                Text("Off", bundle: .lastre).foregroundStyle(.secondary)
            } else if snapshot.rssi == 0 {
                Text("Not connected", bundle: .lastre).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    Text("\(snapshot.rssi) dBm", bundle: .lastre)
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Text(Self.quality(SignalQuality(rssi: snapshot.rssi)), bundle: .lastre)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        VStack(alignment: .leading, spacing: 6) {
            networkRow
            if let snapshot = store.snapshot, snapshot.isAssociated {
                row("Channel") { channelText(snapshot) }
                row("Noise") { Text("\(snapshot.noise) dBm", bundle: .lastre) }
                row("Transmit rate") {
                    Text("\(snapshot.txRate.formatted(.number.precision(.fractionLength(0)))) Mbps", bundle: .lastre)
                }
            }
        }
        .font(.caption)
    }

    @ViewBuilder
    private var networkRow: some View {
        switch store.ssid {
        case let .name(name):
            row("Network") { Text(verbatim: name) }
        case .needsPermission:
            row("Network") {
                Button {
                    // The permission dialog needs the app active; an LSUIElement app isn't by default.
                    NSApp.activate()
                    store.send(.showNetworkNameTapped)
                } label: {
                    Text("Show network name", bundle: .lastre)
                }
                .buttonStyle(.link)
            }
        case .denied:
            row("Network") {
                HStack(spacing: 8) {
                    Text("Hidden", bundle: .lastre).foregroundStyle(.secondary)
                    Button {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                            openURL(url)
                        }
                    } label: {
                        Text("Location Services…", bundle: .lastre)
                    }
                    .buttonStyle(.link)
                }
            }
        case .hidden:
            EmptyView()
        }
    }

    private func row<Value: View>(_ title: LocalizedStringKey, @ViewBuilder value: () -> Value) -> some View {
        HStack {
            Text(title, bundle: .lastre).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            value().monospacedDigit()
        }
    }

    private func channelText(_ snapshot: WiFiSnapshot) -> Text {
        // Numbers, band and width read the same in every language, and the catalog's symbol
        // generation rejects a key made only of format specifiers.
        var parts = [snapshot.band.label]
        if let width = snapshot.width { parts.append("\(width) MHz") }
        return Text(verbatim: "\(snapshot.channel) (\(parts.joined(separator: ", ")))")
    }

    private static func quality(_ quality: SignalQuality) -> LocalizedStringKey {
        switch quality {
        case .excellent: "Excellent signal"
        case .good: "Good signal"
        case .fair: "Fair signal"
        case .weak: "Weak signal"
        }
    }
}
