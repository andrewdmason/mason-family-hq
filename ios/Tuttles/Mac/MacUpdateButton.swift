import MasonKit
import SwiftUI

// Keeping the family Mac's copy current is MasonKit's MacUpdate, shared with
// the Mac Calendar; this is the button Tuttles draws for it.

/// At the foot of the sidebar when a newer build is out: one click updates.
struct MacUpdateButton: View {
    @State private var update = MacUpdate(name: "Tuttles", slug: "tuttles")
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // A stack, not a group: it's there (and checking) even while it shows nothing.
        VStack(spacing: 0) {
            switch update.phase {
            case .none:
                EmptyView()
            case .available:
                Button { Task { await update.install() } } label: {
                    Label("Update Tuttles", systemImage: "arrow.down.circle.fill")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(TuttlesLook.accent).interactive(), in: .capsule)
                .help("A new version of Tuttles is ready. It reopens by itself; your chats stay.")
            case .installing:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Updating…").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            case .failed(let message):
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animation(.default, value: update.phase)
        .task {
            MacUpdate.clearOldCopies()
            await update.check()
            #if DEBUG
            // `--update-from=<zip>`: swap in a build from a file, to try the swap itself.
            if let zip = Launch.value("update-from") {
                try? await update.install(zip: URL(fileURLWithPath: zip), checkingSignature: false)
            }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await update.check() } }
        }
    }
}
