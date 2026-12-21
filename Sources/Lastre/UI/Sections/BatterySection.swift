import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// Battery on the left (hidden without an internal battery), thermal state on the right.
struct BatteryThermalSection: View {
    let store: StoreOf<BatteryFeature>
    let thermal: ThermalLevel

    var body: some View {
        HStack(spacing: 6) {
            if let status = store.status {
                Image(systemName: status.symbolName)
                    .font(.system(size: 16))
                    .foregroundStyle(status.isLow ? .red : .readableGreen)
                Text(status.level, format: .percent.precision(.fractionLength(0)))
                    .font(.headline)
                    .monospacedDigit()
                Text(stateTitle(status.state), bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "thermometer.medium")
                .font(.system(size: 16))
                .foregroundStyle(thermal.color)
            Text(thermal.title, bundle: .module)
                .font(.subheadline)
        }
    }

    private func stateTitle(_ state: BatteryState) -> LocalizedStringKey {
        switch state {
        case .charging: "Charging"
        case .pluggedIn: "Plugged in"
        case .onBattery: "On battery"
        }
    }
}
