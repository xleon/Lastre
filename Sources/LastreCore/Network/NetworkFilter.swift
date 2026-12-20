/// Decides which interfaces count as Internet traffic.
public enum NetworkFilter {
    /// Interface flags from `<net/if.h>`.
    public static let flagUp: UInt32 = 0x1
    public static let flagLoopback: UInt32 = 0x8

    /// Only physical `en*` interfaces that are up and not loopback. Excluded: `utun*` (VPN traffic
    /// duplicates `en0`'s), `bridge*` (duplicates its members'), `awdl*`, `llw*`, `anpi*`, `ap*` and `lo*`.
    public static func counts(name: String, flags: UInt32) -> Bool {
        let suffix = name.dropFirst(2)
        guard name.hasPrefix("en"), !suffix.isEmpty, suffix.allSatisfy(\.isNumber) else { return false }
        return flags & flagUp != 0 && flags & flagLoopback == 0
    }
}
