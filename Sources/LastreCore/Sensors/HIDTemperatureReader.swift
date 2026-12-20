import Foundation

/// Reads every temperature sensor of the HID event system (usage page 0xff00, usage 5),
/// the path that works on Apple Silicon without privileges. Keeps its client between reads.
///
/// Not `Sendable`: the owner serializes the calls (see `SensorsClient`).
public final class HIDTemperatureReader {
    private static let temperatureEventType: Int64 = 15  // kIOHIDEventTypeTemperature
    private let symbols: PrivateSymbols
    private let client: UnsafeRawPointer

    /// `nil` when the private symbols are missing.
    public init?() {
        guard let symbols = PrivateSymbols.shared, let client = symbols.createClient(kCFAllocatorDefault) else {
            return nil
        }
        let matching: [String: Int] = ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5]
        _ = symbols.setMatching(client, matching as CFDictionary)
        self.symbols = symbols
        self.client = client
    }

    deinit {
        Unmanaged<AnyObject>.fromOpaque(client).release()
    }

    public func read() -> [TemperatureSensor] {
        guard let services = symbols.copyServices(client)?.takeRetainedValue() else { return [] }
        var result: [TemperatureSensor] = []
        for index in 0..<CFArrayGetCount(services) {
            guard let service = CFArrayGetValueAtIndex(services, index) else { continue }
            guard let name = symbols.copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String,
                let event = symbols.copyEvent(service, Self.temperatureEventType, 0, 0)
            else { continue }
            defer { Unmanaged<AnyObject>.fromOpaque(event).release() }
            let value = symbols.getFloatValue(event, Int32(Self.temperatureEventType << 16))
            result.append(TemperatureSensor(name: name, celsius: value))
        }
        return result
    }
}
