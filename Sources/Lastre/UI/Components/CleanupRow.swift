import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// What a category is called and what deleting it costs, as `docs/DESIGN.md` describes
/// ("The next build will be a full one"). A function of the section, so each one supplies its own.
struct CleanupCategoryPresentation {
    var title: Text
    var cost: Text?
}

/// A collapsible row of the Development block (simulators, DerivedData, worktrees).
/// Collapsed: the total and what can be freed safely. Expanded: categories with checkboxes,
/// locked items with a padlock, and the buttons that start a deletion (always after a confirmation).
struct CleanupRow: View {
    let store: StoreOf<CleanupSectionFeature>
    let symbol: String
    let title: Text
    let tint: Color
    /// What the collapsed row says when the section's tool is missing, if more specific than the generic text ("Requires Xcode").
    var toolMissingText: Text?
    let presentation: (String) -> CleanupCategoryPresentation

    private static let maxListedNames = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { _ = store.send(.toggleExpanded) }
            } label: {
                summary.contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if store.isExpanded {
                detail.transition(.opacity)
            }
        }
        .confirmationDialog(
            dialogTitle,
            isPresented: Binding(
                get: { store.pendingDeletion != nil },
                set: { if !$0 { store.send(.deletionCancelled) } }
            ),
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                store.send(.deletionConfirmed)
            } label: {
                Text("Delete", bundle: .lastre)
            }
            Button(role: .cancel) {
                store.send(.deletionCancelled)
            } label: {
                Text("Cancel", bundle: .lastre)
            }
        } message: {
            Text(verbatim: dialogMessage)
        }
    }

    // MARK: Summary

    private var summary: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .font(.system(size: 16))
                        .foregroundStyle(tint)
                    title.font(.headline)
                }
                subtitle
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if store.snapshot != nil || !store.isScanning {
                Text(verbatim: Self.bytes(store.totalBytes))
                    .font(.headline.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .opacity(store.isScanning ? 0.5 : 1)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(store.isExpanded ? 90 : 0))
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        if let progress = store.progress {
            HStack(spacing: 6) {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                    .progressViewStyle(.linear)
                    .frame(width: 60)
                Text("Deleting \(progress.done) of \(progress.total)…", bundle: .lastre)
                    .monospacedDigit()
            }
        } else if store.hasDeletionNotice {
            // Also when nothing was freed: a deletion that only failed or skipped must still say so.
            HStack(spacing: 6) {
                if let freed = store.lastFreed {
                    Text("Freed \(Self.bytes(freed))", bundle: .lastre).foregroundStyle(.readableGreen)
                }
                if store.lastFailedCount > 0 {
                    Text("Failed: \(store.lastFailedCount)", bundle: .lastre)
                }
                if store.lastSkippedCount > 0 {
                    Text("Skipped: \(store.lastSkippedCount)", bundle: .lastre)
                        .help(Text("In use or changed since it was calculated", bundle: .lastre))
                }
            }
        } else if store.isScanning {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Calculating…", bundle: .lastre)
                if store.snapshot != nil, store.safeBytes > 0 { Text("· \(Self.bytes(store.safeBytes))").opacity(0.5) }
            }
        } else if let error = store.error, store.snapshot == nil {
            switch error {
            case .toolMissing:
                if let toolMissingText { toolMissingText } else { Text("Required tool not found", bundle: .lastre) }
            case .failed: Text("Couldn't scan", bundle: .lastre)
            }
        } else if store.safeBytes > 0 {
            Text("\(Self.bytes(store.safeBytes)) can be freed safely", bundle: .lastre)
        } else {
            Text("Nothing to clean", bundle: .lastre)
        }
    }

    // MARK: Detail

    private var detail: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(store.categories) { category in
                categoryView(category)
            }
        }
        .padding(.leading, 22)
        .opacity(store.isScanning ? 0.5 : 1)
    }

    private func categoryView(_ category: CleanupCategory) -> some View {
        let info = presentation(category.id)
        let unlocked = category.items.filter { !$0.isLocked }
        let selected = unlocked.filter { store.selection.contains($0.id) }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                info.title.font(.subheadline.weight(.semibold))
                Text(verbatim: Self.bytes(category.items.reduce(0) { $0 + $1.bytes }))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer(minLength: 8)
                Button {
                    store.send(.cleanTapped(categoryID: category.id))
                } label: {
                    selected.count == unlocked.count
                        ? Text("Clean", bundle: .lastre) : Text("Clean selected", bundle: .lastre)
                }
                .controlSize(.small)
                .disabled(selected.isEmpty || store.isDeleting)
            }
            if let cost = info.cost {
                cost.font(.caption).foregroundStyle(.secondary)
            }
            ForEach(category.items) { item in
                itemView(item)
            }
        }
    }

    private func itemView(_ item: CleanupItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if item.isLocked {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
            } else {
                Toggle(isOn: Binding(
                    get: { store.selection.contains(item.id) },
                    set: { _ in store.send(.toggle(item.id)) }
                )) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .frame(width: 16)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: Self.name(item.name)).font(.callout).lineLimit(1).truncationMode(.middle)
                if let line = Self.detailLine(item) {
                    Text(verbatim: line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if let lock = item.lock {
                    Self.lockText(lock).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(verbatim: Self.bytes(item.bytes))
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .opacity(item.isLocked ? 0.7 : 1)
    }

    // MARK: Confirmation

    private var dialogTitle: Text {
        guard let pending = store.pendingDeletion else { return Text(verbatim: "") }
        return Text("Delete \(pending.itemIDs.count) items (\(Self.bytes(pending.bytes)))?", bundle: .lastre)
    }

    /// Up to eight names, then "and N more".
    private var dialogMessage: String {
        guard let pending = store.pendingDeletion else { return "" }
        var lines = pending.names.prefix(Self.maxListedNames).map(Self.name)
        let extra = pending.names.count - Self.maxListedNames
        if extra > 0 {
            lines.append(String(
                format: String(localized: "and %lld more", bundle: .lastre), extra))
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Formatting

    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    private static func name(_ name: CleanupName) -> String {
        switch name {
        case let .verbatim(text): text
        case let .localized(key, count):
            if let count {
                String.localizedStringWithFormat(NSLocalizedString(key, bundle: .lastre, comment: ""), count)
            } else {
                NSLocalizedString(key, bundle: .lastre, comment: "")
            }
        }
    }

    /// `a · b · 3 days ago`, with the date in the system's language.
    private static func detailLine(_ item: CleanupItem) -> String? {
        var parts = item.detail
        if let date = item.date {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            parts.append(formatter.localizedString(for: date, relativeTo: .now))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func lockText(_ lock: LockReason) -> Text {
        switch lock {
        case .booted: Text("Simulator is running", bundle: .lastre)
        case .xcodeRunning: Text("Xcode is open", bundle: .lastre)
        case .uncommittedChanges: Text("Uncommitted changes", bundle: .lastre)
        case let .gitLocked(reason):
            if let reason { Text("Locked by git: \(reason)", bundle: .lastre) } else { Text("Locked by git", bundle: .lastre) }
        case .inUse: Text("In use", bundle: .lastre)
        case .unreachableCommits: Text("Commits that exist nowhere else", bundle: .lastre)
        case .reposFolderUnavailable: Text("The repositories folder is unavailable", bundle: .lastre)
        }
    }
}
