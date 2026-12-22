import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// Battery level and state, with the health (maximum capacity, condition, cycles) in a collapsible detail.
/// Not drawn without an internal battery.
struct BatterySection: View {
    @Bindable var store: StoreOf<BatteryFeature>

    var body: some View {
        if let status = store.status {
            VStack(alignment: .leading, spacing: 8) {
                if let health = store.health {
                    Button {
                        withAnimation(.snappy) { _ = store.send(.setExpanded(!store.isExpanded)) }
                    } label: {
                        summary(status, health: health).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if store.isExpanded {
                        detail(health).transition(.opacity)
                    }
                } else {
                    summary(status, health: nil)
                }
            }
        }
    }

    private func summary(_ status: BatteryStatus, health: BatteryHealth?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: status.symbolName)
                .font(.system(size: 16))
                .foregroundStyle(status.isLow ? .readableRed : .readableGreen)
            Text(status.level, format: .percent.precision(.fractionLength(0)))
                .font(.headline)
                .monospacedDigit()
            Text(stateTitle(status.state), bundle: .lastre)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if let health {
                if let capacity = health.maximumCapacity {
                    Text("Health \(percent(capacity))", bundle: .lastre)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(health.condition == .serviceRecommended ? Color.readableOrange : .secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(store.isExpanded ? 90 : 0))
            }
        }
    }

    @ViewBuilder
    private func detail(_ health: BatteryHealth) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let condition = health.condition {
                row("Condition") {
                    switch condition {
                    case .normal:
                        Text("Battery normal", bundle: .lastre)
                    case .serviceRecommended:
                        Text("Service recommended", bundle: .lastre).foregroundStyle(Color.readableOrange)
                    }
                }
            }
            if let capacity = health.maximumCapacity {
                row("Maximum capacity") { Text(percent(capacity)) }
            }
            if let count = health.cycleCount {
                row("Cycle count") {
                    if let design = health.designCycleCount {
                        Text("\(count) of \(design)", bundle: .lastre)
                    } else {
                        Text(count, format: .number)
                    }
                }
            }
        }
        .font(.caption)
    }

    private func row<Value: View>(_ title: LocalizedStringKey, @ViewBuilder value: () -> Value) -> some View {
        HStack {
            Text(title, bundle: .lastre).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            value().monospacedDigit()
        }
    }

    private func percent(_ value: Int) -> String {
        (Double(value) / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    private func stateTitle(_ state: BatteryState) -> LocalizedStringKey {
        switch state {
        case .charging: "Charging"
        case .pluggedIn: "Plugged in"
        case .onBattery: "On battery"
        }
    }
}
