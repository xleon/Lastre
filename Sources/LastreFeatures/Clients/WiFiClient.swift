import ComposableArchitecture
import LastreCore

/// The Wi-Fi interface reading. `nil` when the Mac has no Wi-Fi interface.
public struct WiFiClient: Sendable {
    public var read: @Sendable () async -> WiFiSnapshot?

    public init(read: @escaping @Sendable () async -> WiFiSnapshot?) {
        self.read = read
    }
}

extension WiFiClient: DependencyKey {
    public static let liveValue: WiFiClient = {
        let reader = WiFiReader()
        return WiFiClient(read: { await Task.detached { reader.read() }.value })
    }()

    public static let testValue = WiFiClient(read: unimplemented("WiFiClient.read", placeholder: nil))
}

extension DependencyValues {
    public var wifi: WiFiClient {
        get { self[WiFiClient.self] }
        set { self[WiFiClient.self] = newValue }
    }
}
