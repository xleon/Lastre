import AppKit
import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// Menu bar icon: the activity symbol plus the CPU percentage, unless Settings hides it. At the Serious and Critical thermal
/// states the symbol is drawn in orange or red (see "Menu bar icon" in docs/DESIGN.md).
///
/// Both are drawn into one image. The menu bar shows only a label's first image, and it draws a
/// label's text with its own proportional digits whatever font the text asks for, so the item's
/// width would follow the digits and slide the open popover, which opens centered under it. The
/// image keeps the width of "100%" in monospaced digits.
struct MenuBarLabel: View {
    let store: StoreOf<AppFeature>

    var body: some View {
        // Without the percentage the CPU isn't read here, so a new sample doesn't redraw the icon.
        let percent = store.settings.showsMenuBarPercent
            ? store.cpu.usage.map { MenuBarPercent.text($0.total) } : nil
        Image(nsImage: Self.image(percent: percent, color: store.thermal.menuBarColor))
            .accessibilityLabel(accessibilityLabel(percent: percent))
    }

    private func accessibilityLabel(percent: String?) -> Text {
        let cpu = Text(verbatim: percent?.trimmingCharacters(in: .whitespaces) ?? "Lastre")
        guard store.thermal.menuBarColor != nil else { return cpu }
        return cpu + Text(verbatim: ", ")
            + Text("Thermal state: \(Text(store.thermal.title, bundle: .lastre))", bundle: .lastre)
    }

    private static let spacing: CGFloat = 4

    /// The symbol and the percentage. A template image, so the menu bar tints it, unless the symbol
    /// carries a thermal color: then the text is drawn in the label color of the menu bar's
    /// appearance, resolved when the image is drawn.
    static func image(percent: String?, color: NSColor?) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)
        var configuration = NSImage.SymbolConfiguration(pointSize: font.pointSize, weight: .regular)
        if let color { configuration = configuration.applying(.init(paletteColors: [color])) }
        let symbol = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) ?? NSImage()

        let textColor: NSColor = color == nil ? .black : .labelColor
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
        let text = percent.map { NSAttributedString(string: $0, attributes: attributes) }
        let textWidth = text == nil ? 0
            : ceil(NSAttributedString(string: MenuBarPercent.text(1), attributes: attributes).size().width)
        let textHeight = ceil(text?.size().height ?? 0)

        let size = NSSize(
            width: ceil(symbol.size.width) + (text == nil ? 0 : spacing + textWidth),
            height: max(ceil(symbol.size.height), textHeight)
        )
        let image = NSImage(size: size, flipped: false) { rect in
            symbol.draw(in: NSRect(
                x: 0, y: (rect.height - symbol.size.height) / 2,
                width: symbol.size.width, height: symbol.size.height
            ))
            if let text {
                let width = text.size().width
                text.draw(at: NSPoint(x: rect.maxX - width, y: (rect.height - textHeight) / 2))
            }
            return true
        }
        image.isTemplate = color == nil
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
