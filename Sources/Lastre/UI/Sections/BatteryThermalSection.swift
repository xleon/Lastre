import LastreCore
import SwiftUI

/// Battery on the left (hidden without an internal battery), thermal state on the right.
struct BatteryThermalSection: View {
    @Environment(AppModel.self) private var app
    @State private var model = BatteryModel()

    var body: some View {
        HStack(spacing: 6) {
            if let status = model.status {
                Image(systemName: status.symbolName)
                    .font(.system(size: 16))
                    .foregroundStyle(status.isLow ? .red : .green)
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
                .foregroundStyle(app.thermal.level.color)
            Text(app.thermal.level.title, bundle: .module)
                .font(.subheadline)
        }
        .task { await app.sampler.attach(model) }
    }

    private func stateTitle(_ state: BatteryState) -> LocalizedStringKey {
        switch state {
        case .charging: "Charging"
        case .pluggedIn: "Plugged in"
        case .onBattery: "On battery"
        }
    }
}
