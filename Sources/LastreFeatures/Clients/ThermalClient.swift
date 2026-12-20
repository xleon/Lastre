import ComposableArchitecture
import Foundation
import LastreCore

/// The system thermal state: its current value and a stream of changes.
public struct ThermalClient: Sendable {
    public var current: @Sendable () -> ThermalLevel
    public var changes: @Sendable () -> AsyncStream<ThermalLevel>

    public init(
        current: @escaping @Sendable () -> ThermalLevel,
        changes: @escaping @Sendable () -> AsyncStream<ThermalLevel>
    ) {
        self.current = current
        self.changes = changes
    }
}

extension ThermalClient: DependencyKey {
    public static let liveValue = ThermalClient(
        current: { ThermalLevel(ProcessInfo.processInfo.thermalState) },
        changes: {
            // `Notification` is not `Sendable`: only the `ThermalLevel` crosses into the stream.
            AsyncStream { continuation in
                let observer = NotificationCenter.default.addObserver(
                    forName: ProcessInfo.thermalStateDidChangeNotification,
                    object: nil,
                    queue: nil
                ) { _ in
                    continuation.yield(ThermalLevel(ProcessInfo.processInfo.thermalState))
                }
                nonisolated(unsafe) let token = observer
                continuation.onTermination = { _ in
                    NotificationCenter.default.removeObserver(token)
                }
            }
        }
    )

    public static let testValue = ThermalClient(
        current: unimplemented("ThermalClient.current", placeholder: .nominal),
        changes: unimplemented("ThermalClient.changes", placeholder: AsyncStream { $0.finish() })
    )
}

extension DependencyValues {
    public var thermal: ThermalClient {
        get { self[ThermalClient.self] }
        set { self[ThermalClient.self] = newValue }
    }
}
