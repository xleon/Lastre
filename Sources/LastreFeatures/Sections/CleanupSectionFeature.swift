import ComposableArchitecture
import Foundation
import LastreCore

/// Why a scan produced nothing. The UI maps each case to a catalog string.
public enum CleanupFailure: Error, Equatable, Sendable {
    /// A tool the scanner needs (`xcrun`, `git`) isn't available.
    case toolMissing
    case failed
}

/// What the user is about to delete, kept as data: the confirmation dialog is built by the view
/// (this target has no string catalog) and shows up to eight names.
public struct PendingDeletion: Equatable, Sendable {
    public var itemIDs: [CleanupItem.ID]
    public var names: [CleanupName]
    public var bytes: Int64
}

/// One cleanable section of the Development block (simulators, DerivedData, worktrees): its last
/// scan, a selection, the confirmation and the deletion that follows.
@Reducer
public struct CleanupSectionFeature {
    @ObservableState
    public struct State: Equatable, Identifiable {
        /// The id of the scanner behind the section.
        public let id: String
        public internal(set) var snapshot: CleanupSnapshot?
        public internal(set) var isScanning = false
        public internal(set) var error: CleanupFailure?
        /// Set while a deletion runs.
        public internal(set) var progress: CleanupProgress?
        public internal(set) var selection: Set<CleanupItem.ID> = []
        /// "Freed X GB", for a few seconds after a deletion.
        public internal(set) var lastFreed: Int64?
        public internal(set) var lastFailedCount = 0
        /// Items the deletion left alone because they were locked by then (in use, changed…).
        public internal(set) var lastSkippedCount = 0
        public internal(set) var pendingDeletion: PendingDeletion?
        public var isExpanded = false

        public init(id: String, snapshot: CleanupSnapshot? = nil) {
            self.id = id
            self.snapshot = snapshot
            if let snapshot { selection = Set(snapshot.categories.flatMap(\.defaultSelection)) }
        }

        public var categories: [CleanupCategory] { snapshot?.categories ?? [] }
        public var isDeleting: Bool { progress != nil }
        /// Whether the last deletion has something to report: what it freed, or what it couldn't delete.
        public var hasDeletionNotice: Bool { lastFreed != nil || lastFailedCount > 0 || lastSkippedCount > 0 }
        /// Everything that can be deleted now.
        public var reclaimableBytes: Int64 { categories.reclaimableBytes }
        /// What can be freed without a second thought.
        public var safeBytes: Int64 { categories.safeBytes }
        /// Total size of the section, locked items included.
        public var totalBytes: Int64 { categories.flatMap(\.items).reduce(0) { $0 + $1.bytes } }

        /// Selected items that can still be deleted, optionally within one category.
        func selectedItems(in categoryID: String? = nil) -> [CleanupItem] {
            categories
                .filter { categoryID == nil || $0.id == categoryID }
                .flatMap(\.items)
                .filter { selection.contains($0.id) && !$0.isLocked }
        }
    }

    public enum Action: Equatable {
        case refresh
        case refreshIfStale
        case scanFinished(Result<[CleanupCategory], CleanupFailure>)
        case toggleExpanded
        case toggle(CleanupItem.ID)
        case cleanTapped(categoryID: String?)
        case deletionConfirmed
        case deletionCancelled
        case cleanProgress(CleanupProgress)
        case cleanFinished(CleanupReport)
        case freedNoticeExpired
    }

    struct ScanID: Hashable { var section: String }
    enum CancelID { case freedNotice }

    @Dependency(\.cleanup) var cleanup
    @Dependency(\.date.now) var now
    @Dependency(\.continuousClock) var clock

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .refresh:
                // A scan would read the disk while a deletion changes it; the batch re-scans when done.
                if state.isDeleting { return .none }
                return scan(&state)

            case .refreshIfStale:
                if state.isScanning || state.isDeleting { return .none }
                if let snapshot = state.snapshot,
                   !snapshot.isStale(now: now), snapshot.key == cleanup.cacheKey(state.id) { return .none }
                return scan(&state)

            case let .scanFinished(.success(categories)):
                state.isScanning = false
                state.error = nil
                let snapshot = CleanupSnapshot(scannedAt: now, categories: categories, key: cleanup.cacheKey(state.id))
                state.updateSelection(for: snapshot)
                state.snapshot = snapshot
                let id = state.id
                let cleanup = cleanup
                return .run { _ in await cleanup.saveCache(id, snapshot) }

            case let .scanFinished(.failure(failure)):
                state.isScanning = false
                state.error = failure
                return .none

            case .toggleExpanded:
                state.isExpanded.toggle()
                return .none

            case let .toggle(id):
                guard state.categories.flatMap(\.items).contains(where: { $0.id == id && !$0.isLocked }) else { return .none }
                if !state.selection.insert(id).inserted { state.selection.remove(id) }
                return .none

            case let .cleanTapped(categoryID):
                guard !state.isDeleting else { return .none }
                let items = state.selectedItems(in: categoryID)
                guard !items.isEmpty else { return .none }
                state.pendingDeletion = PendingDeletion(
                    itemIDs: items.map(\.id), names: items.map(\.name), bytes: items.reduce(0) { $0 + $1.bytes })
                return .none

            case .deletionCancelled:
                state.pendingDeletion = nil
                return .none

            case .deletionConfirmed:
                guard let pending = state.pendingDeletion, !state.isDeleting else { return .none }
                state.pendingDeletion = nil
                state.progress = CleanupProgress(done: 0, total: pending.itemIDs.count)
                state.lastFreed = nil
                state.lastFailedCount = 0
                state.lastSkippedCount = 0
                state.isScanning = false
                let ids = Set(pending.itemIDs)
                let categories = state.categories.compactMap { category -> CleanupCategory? in
                    var category = category
                    category.items.removeAll { !ids.contains($0.id) }
                    return category.items.isEmpty ? nil : category
                }
                let section = state.id
                let cleanup = cleanup
                return .merge(
                    // A scan in flight would read the disk while it changes.
                    .cancel(id: ScanID(section: section)),
                    .cancel(id: CancelID.freedNotice),
                    .run { send in
                        for await event in cleanup.clean(section, categories) {
                            switch event {
                            case let .progress(progress): await send(.cleanProgress(progress))
                            case let .finished(report): await send(.cleanFinished(report))
                            }
                        }
                    }
                )

            case let .cleanProgress(progress):
                guard state.isDeleting else { return .none }
                state.progress = progress
                return .none

            case let .cleanFinished(report):
                state.progress = nil
                state.selection.subtract(report.succeeded)
                state.lastFreed = report.freed > 0 ? report.freed : nil
                state.lastFailedCount = report.failed.count
                state.lastSkippedCount = report.skipped.count
                let clock = clock
                return .merge(
                    scan(&state),
                    .run { send in
                        try await clock.sleep(for: .seconds(5))
                        await send(.freedNoticeExpired)
                    }
                    .cancellable(id: CancelID.freedNotice, cancelInFlight: true)
                )

            case .freedNoticeExpired:
                state.lastFreed = nil
                state.lastFailedCount = 0
                state.lastSkippedCount = 0
                return .none
            }
        }
    }

    /// Starts a scan; a new one cancels the one in flight. Low priority: sizes are a background job.
    private func scan(_ state: inout State) -> Effect<Action> {
        state.isScanning = true
        let section = state.id
        let cleanup = cleanup
        return .run(priority: .utility) { send in
            do {
                await send(.scanFinished(.success(try await cleanup.scan(section))))
            } catch is CancellationError {
            } catch let error as CleanupScanError {
                if case .toolMissing = error { await send(.scanFinished(.failure(.toolMissing))) }
                else { await send(.scanFinished(.failure(.failed))) }
            } catch {
                await send(.scanFinished(.failure(.failed)))
            }
        }
        .cancellable(id: ScanID(section: section), cancelInFlight: true)
    }
}

extension CleanupSectionFeature.State {
    /// Keeps what the user chose for items that are still there, and checks the safe items that are new.
    mutating func updateSelection(for snapshot: CleanupSnapshot) {
        let known = Set(categories.flatMap(\.items).map(\.id))
        let unlocked = Set(snapshot.categories.flatMap(\.items).filter { !$0.isLocked }.map(\.id))
        var next = selection.intersection(unlocked)
        for id in snapshot.categories.flatMap(\.defaultSelection) where !known.contains(id) {
            next.insert(id)
        }
        selection = next
    }
}
