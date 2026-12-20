import IOKit.ps

/// Reads the internal battery with `IOPSCopyPowerSourcesInfo` (about 45 µs).
public struct BatteryReader: Sendable {
    public init() {}

    public func read() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        let descriptions = list.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        }
        return BatteryStatus.parse(descriptions)
    }
}
