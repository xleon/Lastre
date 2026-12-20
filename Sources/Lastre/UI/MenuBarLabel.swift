import AppKit
import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// Menu bar icon: the activity symbol plus the CPU percentage. At the Serious and Critical thermal
/// states the symbol is drawn in orange or red (see "Menu bar icon" in docs/DESIGN.md).
struct MenuBarLabel: View {
    let store: StoreOf<AppFeature>

    var body: some View {
        HStack(spacing: 4) {
            symbol
            if let usage = store.cpu.usage {
                Text(usage.total.formatted(.percent.precision(.fractionLength(0))))
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var symbol: some View {
        if let color = store.thermal.menuBarColor, let image = Self.coloredSymbol("waveform.path.ecg", color: color) {
            Image(nsImage: image)
                .accessibilityLabel(Text("Thermal state: \(Text(store.thermal.title, bundle: .module))", bundle: .module))
        } else {
            Image(systemName: "waveform.path.ecg")
        }
    }

    /// A non-template image, so the menu bar keeps its color.
    private static func coloredSymbol(_ name: String, color: NSColor) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(paletteColors: [color])
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        else { return nil }
        image.isTemplate = false
        return image
    }
}

extension ThermalLevel {
    /// Only the two states that need attention change the icon.
    var menuBarColor: NSColor? {
        switch self {
        case .serious: .systemOrange
        case .critical: .systemRed
        case .nominal, .fair: nil
        }
    }
}
