import Observation

/// Drives every registered `MetricSource`: each `openInterval` while the popover is open,
/// each `closedInterval` while it is closed (and only for sources with `samplesWhileClosed`).
@MainActor @Observable
public final class Sampler {
    public var openInterval: Duration = .seconds(1)
    public var closedInterval: Duration = .seconds(2)

    /// Switching to `true` runs an immediate tick and restarts the loop.
    public var isPopoverOpen = false {
        didSet {
            guard isPopoverOpen != oldValue, isRunning else { return }
            restart()
        }
    }

    @ObservationIgnored private var sources: [ObjectIdentifier: any MetricSource] = [:]
    @ObservationIgnored private var order: [ObjectIdentifier] = []
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var isTicking = false

    public private(set) var isRunning = false

    public init() {}

    public var sourceCount: Int { sources.count }

    public func register(_ source: any MetricSource) {
        let id = ObjectIdentifier(source)
        guard sources[id] == nil else { return }
        sources[id] = source
        order.append(id)
    }

    public func unregister(_ source: any MetricSource) {
        let id = ObjectIdentifier(source)
        sources[id] = nil
        order.removeAll { $0 == id }
    }

    /// Registers `source` and suspends until the calling task is cancelled, then unregisters it.
    /// Use as `.task { await sampler.attach(model) }`.
    public func attach(_ source: any MetricSource) async {
        register(source)
        defer { unregister(source) }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3600))
        }
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        restart()
    }

    public func stop() {
        isRunning = false
        loop?.cancel()
        loop = nil
    }

    /// Samples the due sources once. Skipped if the previous tick is still running.
    public func tick() async {
        guard !isTicking else { return }
        isTicking = true
        defer { isTicking = false }
        let open = isPopoverOpen
        let due = order.compactMap { sources[$0] }.filter { open || $0.samplesWhileClosed }
        for source in due {
            await source.sample()
        }
    }

    private func restart() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.tick()
                let interval = self.isPopoverOpen ? self.openInterval : self.closedInterval
                try? await Task.sleep(for: interval)
            }
        }
    }
}
