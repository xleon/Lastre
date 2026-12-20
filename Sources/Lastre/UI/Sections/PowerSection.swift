import ComposableArchitecture
import Foundation
import LastreCore
import LastreFeatures
import SwiftUI

/// Chip and GPU temperatures and fans, collapsed by default. Hidden when the machine reports none of them.
struct PowerSection: View {
    @Bindable var store: StoreOf<PowerFeature>

    var body: some View {
        if store.hasData {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.snappy) { $store.isExpanded.sending(\.setExpanded).wrappedValue.toggle() }
                } label: {
                    header.contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if store.isExpanded {
                    VStack(alignment: .leading, spacing: 10) {
                        if store.chip != nil || store.gpu != nil {
                            HStack(alignment: .top, spacing: 12) {
                                if let chip = store.chip {
                                    TemperatureCell(title: "Chip", stat: chip)
                                }
                                if let gpu = store.gpu {
                                    TemperatureCell(title: "GPU", stat: gpu)
                                }
                            }
                        }
                        ForEach(store.fans, id: \.index) { fan in
                            FanRow(fan: fan)
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "thermometer.high")
                .font(.system(size: 16))
                .foregroundStyle(.pink)
            Text("Power and temperatures", bundle: .module)
                .font(.headline)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(store.isExpanded ? 90 : 0))
        }
    }
}

private func degrees(_ celsius: Double) -> String {
    Measurement(value: celsius, unit: UnitTemperature.celsius)
        .formatted(.measurement(width: .narrow, numberFormatStyle: .number.precision(.fractionLength(0))))
}

private struct TemperatureCell: View {
    let title: LocalizedStringKey
    let stat: TemperatureStat

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title, bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("\(degrees(stat.average)) avg", bundle: .module)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
            detail
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var detail: some View {
        if let performance = stat.performanceAverage {
            Text("P-cores avg \(degrees(performance)) · max \(degrees(stat.maximum))", bundle: .module)
        } else {
            let sensors = String(localized: "\(stat.count) sensors", bundle: .module)
            Text("Hottest \(degrees(stat.maximum)) · \(sensors)", bundle: .module)
        }
    }
}

private struct FanRow: View {
    let fan: Fan

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Fan \(fan.index + 1)", bundle: .module)
                .font(.subheadline)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if fan.isOff {
                    Text("Off", bundle: .module)
                } else {
                    Text("\(fan.current.formatted(.number.precision(.fractionLength(0)))) rpm", bundle: .module)
                        .monospacedDigit()
                }
                if fan.maximum > 0 {
                    let low = fan.minimum.formatted(.number.precision(.fractionLength(0)))
                    let high = fan.maximum.formatted(.number.precision(.fractionLength(0)))
                    Text("\(low) – \(high) rpm", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
    }
}
