import Foundation

/// The CPU percentage shown in the menu bar, always as wide as "100%".
///
/// The menu bar item is as wide as its text, and the popover opens centered under it: a value that
/// goes from "8%" to "12%" would widen the item and slide the open popover sideways. Short values
/// are padded with figure spaces, which are as wide as a digit in monospaced digits.
public enum MenuBarPercent {
    /// U+2007 FIGURE SPACE.
    static let figureSpace = "\u{2007}"

    public static func text(_ fraction: Double, locale: Locale = .current) -> String {
        let clamped = min(max(fraction, 0), 1)
        let digits = String(Int((clamped * 100).rounded())).count
        let formatted = clamped.formatted(.percent.precision(.fractionLength(0)).locale(locale))
        return String(repeating: figureSpace, count: max(0, 3 - digits)) + formatted
    }
}
