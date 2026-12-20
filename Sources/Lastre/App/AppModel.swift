import LastreCore
import Observation

/// Root observable state, injected into the view tree with `.environment`.
/// Later tasks add their metric models here; each one is a `MetricSource` that
/// registers with `sampler` through `.task { await sampler.attach(model) }`.
@MainActor @Observable
final class AppModel {
    let thermal = ThermalMonitor()
    let sampler = Sampler()

    init() {
        sampler.start()
    }
}
