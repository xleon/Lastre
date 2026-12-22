import ComposableArchitecture
import LastreCore

/// Root of the app: owns the sampling clock, the thermal level and one child reducer per section.
@Reducer
public struct AppFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var isPopoverOpen = false
        public internal(set) var thermal: ThermalLevel = .nominal
        public var openInterval: Duration { .seconds(settings.effectiveInterval) }
        public var closedInterval: Duration = .seconds(5)

        public var settings = SettingsFeature.State()

        public var cpu = CPUFeature.State()
        public var gpu = GPUFeature.State()
        public var memory = MemoryFeature.State()
        public var network = NetworkFeature.State()
        public var wifi = WiFiFeature.State()
        public var storage = StorageFeature.State()
        public var disk = DiskFeature.State()
        public var battery = BatteryFeature.State()
        public var topApps = TopAppsFeature.State()
        public var power = PowerFeature.State()
        public var developer = DeveloperFeature.State()
        public var claudeUsage = SubscriptionUsageFeature.State(agent: .claude)
        public var codexUsage = SubscriptionUsageFeature.State(agent: .codex)

        public init() {}

        /// Whether the popover draws the section: its setting is on and it has something to show.
        /// Only the subscription sections and the battery (on a Mac without one) can be empty.
        public func shows(_ section: SectionID) -> Bool {
            guard settings.isVisible(section) else { return false }
            switch section {
            case .claude: return claudeUsage.isShown
            case .codex: return codexUsage.isShown
            case .battery: return battery.status != nil
            default: return true
            }
        }
    }

    public enum Action: Equatable {
        case appLaunched
        case popoverVisibilityChanged(Bool)
        case tick
        case thermalChanged(ThermalLevel)

        case settings(SettingsFeature.Action)

        case cpu(CPUFeature.Action)
        case gpu(GPUFeature.Action)
        case memory(MemoryFeature.Action)
        case network(NetworkFeature.Action)
        case wifi(WiFiFeature.Action)
        case storage(StorageFeature.Action)
        case disk(DiskFeature.Action)
        case battery(BatteryFeature.Action)
        case topApps(TopAppsFeature.Action)
        case power(PowerFeature.Action)
        case developer(DeveloperFeature.Action)
        case claudeUsage(SubscriptionUsageFeature.Action)
        case codexUsage(SubscriptionUsageFeature.Action)
    }

    enum CancelID { case sampling }

    /// Sections that keep sampling while the popover is closed (the CPU shown in the menu bar icon).
    enum ClosedSection { case cpu }
    static let closedSections: [ClosedSection] = [.cpu]

    @Dependency(\.continuousClock) var clock
    @Dependency(\.thermal) var thermal

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(state: \.settings, action: \.settings) { SettingsFeature() }
        Scope(state: \.cpu, action: \.cpu) { CPUFeature() }
        Scope(state: \.gpu, action: \.gpu) { GPUFeature() }
        Scope(state: \.memory, action: \.memory) { MemoryFeature() }
        Scope(state: \.network, action: \.network) { NetworkFeature() }
        Scope(state: \.wifi, action: \.wifi) { WiFiFeature() }
        Scope(state: \.storage, action: \.storage) { StorageFeature() }
        Scope(state: \.disk, action: \.disk) { DiskFeature() }
        Scope(state: \.battery, action: \.battery) { BatteryFeature() }
        Scope(state: \.topApps, action: \.topApps) { TopAppsFeature() }
        Scope(state: \.power, action: \.power) { PowerFeature() }
        Scope(state: \.developer, action: \.developer) { DeveloperFeature() }
        Scope(state: \.claudeUsage, action: \.claudeUsage) { SubscriptionUsageFeature() }
        Scope(state: \.codexUsage, action: \.codexUsage) { SubscriptionUsageFeature() }

        Reduce { state, action in
            switch action {
            case .appLaunched:
                // The first read of the subscription and battery sections happens now, not when the popover
                // opens, so a section doesn't pop in while the user looks at it.
                return .merge(
                    sampling(state),
                    watchThermal(),
                    visible(state, .battery, .send(.battery(.tick))),
                    visible(state, .claude, .send(.claudeUsage(.tick))),
                    visible(state, .codex, .send(.codexUsage(.tick)))
                )

            case let .popoverVisibilityChanged(isOpen):
                guard isOpen != state.isPopoverOpen else { return .none }
                state.isPopoverOpen = isOpen
                // Opening the popover refreshes the Development block's stale sizes.
                return isOpen ? .merge(sampling(state), .send(.developer(.popoverOpened))) : sampling(state)

            case .tick:
                guard state.isPopoverOpen else {
                    return .merge(Self.closedSections.map { section -> Effect<Action> in
                        switch section {
                        case .cpu: .send(.cpu(.tick))
                        }
                    })
                }
                // The CPU is always sampled (menu bar icon); any other section only while it is visible.
                return .merge(
                    .send(.cpu(.tick)),
                    visible(state, .gpu, .send(.gpu(.tick))),
                    visible(state, .memory, .send(.memory(.tick))),
                    visible(state, .network, .send(.network(.tick))),
                    visible(state, .wifi, .send(.wifi(.tick))),
                    visible(state, .storage, .send(.storage(.tick))),
                    visible(state, .disk, .send(.disk(.tick))),
                    visible(state, .battery, .send(.battery(.tick))),
                    visible(state, .topApps, .send(.topApps(.tick))),
                    visible(state, .power, .send(.power(.tick))),
                    visible(state, .developer, .send(.developer(.tick))),
                    visible(state, .claude, .send(.claudeUsage(.tick))),
                    visible(state, .codex, .send(.codexUsage(.tick)))
                )

            case let .thermalChanged(level):
                state.thermal = level
                return .none

            case .settings(.reposFolderChosen):
                // A new repositories folder changes what these rows show: scan them again.
                let ids = [BuildFoldersScanner.scannerID, WorktreesScanner.scannerID]
                return .merge(ids.filter { state.developer.sections[id: $0] != nil }.map {
                    .send(.developer(.sections(.element(id: $0, action: .refresh))))
                })

            case .settings(.showMenuBarPercentToggled):
                return state.isPopoverOpen ? .none : sampling(state)

            case .settings(.sampleIntervalChanged):
                return state.isPopoverOpen ? sampling(state) : .none

            case .settings, .cpu, .gpu, .memory, .network, .wifi, .storage, .disk, .battery,
                .topApps, .power, .developer, .claudeUsage, .codexUsage:
                return .none
            }
        }
    }

    /// One tick now, then one per interval. Restarted whenever the popover opens or closes.
    /// Stopped while it is closed if the menu bar doesn't show the percentage: nothing needs the CPU then.
    private func sampling(_ state: State) -> Effect<Action> {
        guard state.isPopoverOpen || state.settings.showsMenuBarPercent else {
            return .cancel(id: CancelID.sampling)
        }
        let interval = state.isPopoverOpen ? state.openInterval : state.closedInterval
        let clock = clock
        return .run { send in
            await send(.tick)
            for await _ in clock.timer(interval: interval) {
                await send(.tick)
            }
        }
        .cancellable(id: CancelID.sampling, cancelInFlight: true)
    }

    private func visible(_ state: State, _ section: SectionID, _ effect: Effect<Action>) -> Effect<Action> {
        state.settings.isVisible(section) ? effect : .none
    }

    private func watchThermal() -> Effect<Action> {
        let thermal = thermal
        return .run { send in
            await send(.thermalChanged(thermal.current()))
            for await level in thermal.changes() {
                await send(.thermalChanged(level))
            }
        }
    }
}
