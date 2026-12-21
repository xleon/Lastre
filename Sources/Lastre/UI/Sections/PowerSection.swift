import ComposableArchitecture
import Foundation
import LastreCore
import LastreFeatures
import SwiftUI

/// Chip and GPU temperatures, fans and power, collapsed by default. Hidden when the machine reports none of them.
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
                        PowerBlock(system: store.system, components: store.components)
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

private func watts(_ value: Double) -> String {
    Measurement(value: value, unit: UnitPower.watts)
        .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(2))))
}

/// "System" (`PSTR`) and one row per component whose energy counter moves, with bars relative to the larger of
/// the system power and the sum of the components.
private struct PowerBlock: View {
    let system: Double?
    let components: [PowerComponent]

    var body: some View {
        if system != nil || !components.isEmpty {
            let scale = max(system ?? 0, components.reduce(0) { $0 + $1.watts })
            VStack(alignment: .leading, spacing: 6) {
                if let system {
                    Text("System \(watts(system))", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                ForEach(components, id: \.kind) { component in
                    PowerRow(component: component, scale: scale)
                }
            }
        }
    }
}

private struct PowerRow: View {
    let component: PowerComponent
    let scale: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                title.font(.subheadline)
                Spacer(minLength: 8)
                Text(watts(component.watts))
                    .font(.subheadline)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 4)
        }
    }

    private var fraction: Double {
        scale > 0 ? min(max(component.watts / scale, 0), 1) : 0
    }

    private var color: Color {
        switch component.kind {
        case .cpu: .blue
        case .gpu: .red
        case .memory: .purple
        case .neuralEngine: .readableTeal
        }
    }

    @ViewBuilder private var title: some View {
        switch component.kind {
        case .cpu: Text("CPU", bundle: .module)
        case .gpu: Text("GPU", bundle: .module)
        case .memory: Text("Memory", bundle: .module)
        case .neuralEngine: Text("Neural Engine", bundle: .module)
        }
    }
}
