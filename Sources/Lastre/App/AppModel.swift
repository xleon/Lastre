import LastreCore
import Observation

/// Root observable state, injected into the view tree with `.environment`.
/// Later tasks add their samplers and scanners here.
@MainActor @Observable
final class AppModel {
    let thermal = ThermalMonitor()
}
