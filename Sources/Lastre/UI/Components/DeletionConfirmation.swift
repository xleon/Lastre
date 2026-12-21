import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// The delete confirmation of the Development block, drawn over the popover content. Not a
/// `.confirmationDialog` or an `NSAlert`: both open another window, and the menu popover closes as
/// soon as it loses focus, taking the dialog with it before its "Delete" button gets the click.
///
/// One child store per section, as the rows use: reading `pendingDeletion` through the block's
/// `sections` array doesn't observe changes inside an element, so the card never appeared.
struct DeletionConfirmation: View {
    let store: StoreOf<DeveloperFeature>

    var body: some View {
        ZStack {
            ForEach(store.scope(state: \.sections, action: \.sections)) { section in
                SectionConfirmation(store: section)
            }
        }
    }
}

/// The card for one section, while it has a deletion waiting to be confirmed.
private struct SectionConfirmation: View {
    let store: StoreOf<CleanupSectionFeature>

    private static let maxListedNames = 8

    var body: some View {
        ZStack {
            if let pending = store.pendingDeletion {
                // Blocks clicks on the content behind and does nothing else: Cancel and Esc cancel.
                Color.black.opacity(0.3)
                    .contentShape(Rectangle())
                    .onTapGesture {}
                card(pending)
            }
        }
        .animation(.snappy(duration: 0.2), value: store.pendingDeletion)
    }

    private func card(_ pending: PendingDeletion) -> some View {
        VStack(spacing: 12) {
            Text("Delete \(pending.itemIDs.count) items (\(CleanupRow.bytes(pending.bytes)))?", bundle: .lastre)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(verbatim: Self.message(pending))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(role: .cancel) {
                    store.send(.deletionCancelled)
                } label: {
                    Text("Cancel", bundle: .lastre).frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.cancelAction)
                Button(role: .destructive) {
                    store.send(.deletionConfirmed)
                } label: {
                    Text("Delete", bundle: .lastre).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
            .controlSize(.large)
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 280)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator)
        }
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
        .transition(.opacity)
    }

    /// Up to eight names, then "and N more".
    private static func message(_ pending: PendingDeletion) -> String {
        var lines = pending.names.prefix(maxListedNames).map(CleanupRow.name)
        let extra = pending.names.count - maxListedNames
        if extra > 0 {
            lines.append(String(format: String(localized: "and %lld more", bundle: .lastre), extra))
        }
        return lines.joined(separator: "\n")
    }
}
