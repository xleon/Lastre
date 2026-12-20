import ComposableArchitecture
import Foundation
import LastreCore

/// The "Development" block: one `CleanupSectionFeature` per registered scanner. Sizes are computed
/// in the background, when the popover opens if the cache is older than 10 minutes and on demand.
@Reducer
public struct DeveloperFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var sections: IdentifiedArrayOf<CleanupSectionFeature.State> = []
        var hasLoadedCache = false
        /// The repositories folder from Settings: the Worktrees row depends on it.
        @SharedReader(.reposFolder) public var reposFolder: URL?

        public init() {}

        /// Everything that can be deleted now, across sections.
        public var totalReclaimable: Int64 { sections.reduce(0) { $0 + $1.reclaimableBytes } }
        public var isScanning: Bool { sections.contains { $0.isScanning } }
    }

    public enum Action: Equatable {
        case tick
        /// The popover opened: register the sections, load the cache and scan what is stale.
        case popoverOpened
        case cacheLoaded([String: CleanupSnapshot])
        case refreshTapped
        case sections(IdentifiedActionOf<CleanupSectionFeature>)
    }

    @Dependency(\.cleanup) var cleanup

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                return .none

            case .popoverOpened:
                if state.sections.isEmpty {
                    state.sections = IdentifiedArray(uniqueElements: cleanup.scannerIDs().map { CleanupSectionFeature.State(id: $0) })
                }
                guard state.hasLoadedCache else {
                    state.hasLoadedCache = true
                    let cleanup = cleanup
                    return .run { send in await send(.cacheLoaded(await cleanup.loadCache())) }
                }
                return refresh(state, action: .refreshIfStale)

            case let .cacheLoaded(snapshots):
                for id in state.sections.ids where state.sections[id: id]?.snapshot == nil {
                    // A snapshot made under another key (another repositories folder) isn't shown.
                    if let snapshot = snapshots[id], snapshot.key == cleanup.cacheKey(id) {
                        state.sections[id: id] = CleanupSectionFeature.State(id: id, snapshot: snapshot)
                    }
                }
                return refresh(state, action: .refreshIfStale)

            case .refreshTapped:
                return refresh(state, action: .refresh)

            case .sections:
                return .none
            }
        }
        .forEach(\.sections, action: \.sections) { CleanupSectionFeature() }
    }

    private func refresh(_ state: State, action: CleanupSectionFeature.Action) -> Effect<Action> {
        .merge(state.sections.ids.map { .send(.sections(.element(id: $0, action: action))) })
    }
}
