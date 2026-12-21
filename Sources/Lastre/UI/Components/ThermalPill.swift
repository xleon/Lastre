import LastreCore
import SwiftUI

extension ThermalLevel {
    /// Shared by the header pill and the battery row.
    var color: Color {
        switch self {
        case .nominal: .readableGreen
        case .fair: .readableYellow
        case .serious: .readableOrange
        case .critical: .red
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .nominal: "Nominal"
        case .fair: "Fair"
        case .serious: "Serious"
        case .critical: "Critical"
        }
    }
}

/// Colored dot plus the thermal state name (Nominal, Fair, Serious, Critical).
struct ThermalPill: View {
    let level: ThermalLevel

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(level.color).frame(width: 7, height: 7)
            Text(level.title, bundle: .module).font(.caption.weight(.medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(level.color.opacity(0.15), in: Capsule())
    }
}
