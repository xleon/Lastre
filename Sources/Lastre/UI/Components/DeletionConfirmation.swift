import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// The delete confirmation of the Development block, drawn over the popover content. Not a
/// `.confirmationDialog` or an `NSAlert`: both open another window, and the menu popover closes as
/// soon as it loses focus, taking the dialog with it before its "Delete" button gets the click.
struct DeletionConfirmation: View {
    let store: StoreOf<DeveloperFeature>

    private static let maxListedNames = 8

    var body: some View {
        if let section = store.sections.first(where: { $0.pendingDeletion != nil }),
           let pending = section.pendingDeletion {
            ZStack {
                // Blocks clicks on the content behind, and does nothing else. It must not cancel: in the
                // menu popover the app isn't active, so the button that asked for the confirmation acts
                // on mouse down, the card appears under the pointer, and the mouse up would land here.
                Color.black.opacity(0.3)
                    .contentShape(Rectangle())
                    .onTapGesture {}
                card(pending, sectionID: section.id)
            }
            .transition(.opacity)
        }
    }

    private func card(_ pending: PendingDeletion, sectionID: String) -> some View {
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
                    send(.deletionCancelled, to: sectionID)
                } label: {
                    Text("Cancel", bundle: .lastre).frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.cancelAction)
                Button(role: .destructive) {
                    send(.deletionConfirmed, to: sectionID)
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
    }

    private func send(_ action: CleanupSectionFeature.Action, to sectionID: String) {
        store.send(.sections(.element(id: sectionID, action: action)))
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
