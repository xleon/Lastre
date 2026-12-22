import AppKit
import SwiftUI

/// The light system colors in a darker shade in light mode, where the standard ones are too faint
/// on the popover's light background. The light shades are the system's own "Increase contrast"
/// variants; dark mode keeps the standard colors.
extension ShapeStyle where Self == Color {
    static var readableGreen: Color { ReadablePalette.green }
    static var readableRed: Color { ReadablePalette.red }
    static var readableYellow: Color { ReadablePalette.yellow }
    static var readableOrange: Color { ReadablePalette.orange }
    static var readableMint: Color { ReadablePalette.mint }
    static var readableTeal: Color { ReadablePalette.teal }
    static var readableCyan: Color { ReadablePalette.cyan }
}

private enum ReadablePalette {
    static let green = adaptive(light: (0.141, 0.541, 0.239), dark: .systemGreen)
    static let red = adaptive(light: (0.914, 0.082, 0.176), dark: .systemRed)
    static let yellow = adaptive(light: (0.631, 0.416, 0.0), dark: .systemYellow)
    static let orange = adaptive(light: (0.788, 0.204, 0.0), dark: .systemOrange)
    static let mint = adaptive(light: (0.047, 0.506, 0.482), dark: .systemMint)
    static let teal = adaptive(light: (0.0, 0.510, 0.600), dark: .systemTeal)
    static let cyan = adaptive(light: (0.0, 0.443, 0.643), dark: .systemCyan)

    private static func adaptive(light: (CGFloat, CGFloat, CGFloat), dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? dark
                : NSColor(srgbRed: light.0, green: light.1, blue: light.2, alpha: 1)
        })
    }
}
