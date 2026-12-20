import Foundation
import Observation

/// Thermal pressure level, mirroring `ProcessInfo.ThermalState`.
public enum ThermalLevel: Sendable, Equatable {
    case nominal, fair, serious, critical

    public init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .critical
        }
    }
}

/// Publishes the system thermal state. Shared by the header, the menu bar icon and the battery row.
@MainActor @Observable
public final class ThermalMonitor {
    public private(set) var level: ThermalLevel

    @ObservationIgnored
    private nonisolated(unsafe) var observer: NSObjectProtocol?

    public init() {
        level = ThermalLevel(ProcessInfo.processInfo.thermalState)
        observer = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.level = ThermalLevel(ProcessInfo.processInfo.thermalState)
            }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }
}
