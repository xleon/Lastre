import Foundation
import IOKit

/// Reads cycles from the `AppleSmartBattery` registry entry and the condition and maximum capacity
/// from `system_profiler`, the only public source of the figures System Settings shows.
public struct BatteryHealthReader: Sendable {
    static let executable = URL(fileURLWithPath: "/usr/sbin/system_profiler")
    static let arguments = ["SPPowerDataType", "-json"]
    static let timeout: Duration = .seconds(10)

    private let runner: any CommandRunning

    public init(runner: any CommandRunning = ProcessRunner()) {
        self.runner = runner
    }

    public func read() async -> BatteryHealth? {
        var output: Data?
        if let result = try? await runner.run(Self.executable, Self.arguments, timeout: Self.timeout), result.status == 0 {
            output = Data(result.stdout.utf8)
        }
        return BatteryHealth.parse(registry: Self.registryProperties(), systemProfiler: output)
    }

    /// Root properties of `AppleSmartBattery`; `nil` without one.
    static func registryProperties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dictionary = properties?.takeRetainedValue() as? [String: Any]
        else { return nil }
        return dictionary
    }
}
