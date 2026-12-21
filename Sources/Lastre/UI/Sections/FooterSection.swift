import SwiftUI

struct FooterSection: View {
    var body: some View {
        HStack {
            Button {
                AppActions.openActivityMonitor()
            } label: {
                Label {
                    Text("Activity Monitor", bundle: .lastre)
                } icon: {
                    Image(systemName: "arrow.up.right")
                }
            }
            Spacer()
            Button {
                AppActions.quit()
            } label: {
                Text("Quit", bundle: .lastre)
            }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
    }
}
