import Foundation

public enum ByteText {
    /// Decimal bytes, like Finder ("23.4 GB"). Zero is "0 KB": by default `ByteCountFormatter` spells
    /// it out in some languages ("Zero KB").
    public static func file(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        if bytes == 0 {
            formatter.allowsNonnumericFormatting = false
            formatter.allowedUnits = .useKB
        }
        return formatter.string(fromByteCount: bytes)
    }
}
