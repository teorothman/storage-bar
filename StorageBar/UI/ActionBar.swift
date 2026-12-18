import SwiftUI

/// The buttons for one row. A cleanup is confirmed in place: pressing its button
/// swaps the bar for what will happen and a button that says how much goes.
struct ActionBar: View {
    /// The item or suspect these actions belong to.
    let owner: String
    let suspectID: String
    let path: String?
    let actions: [CleanupAction]
    let model: StorageModel
    @Binding var pendingAction: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let action = actions.first(where: { key($0) == pendingAction }) {
                confirmation(for: action)
            } else {
                buttons
            }
            ForEach(actions) { action in
                if let reason = action.blockedReason {
                    Text("\(action.title): \(reason)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let failure = model.failures[key(action)] {
                    Label(failure, systemImage: "xmark.octagon.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var buttons: some View {
        HStack(spacing: 6) {
            if let path {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                        .labelStyle(.iconOnly)
                }
                .help("Reveal in Finder")
            }
            ForEach(actions) { action in
                if model.runningAction == key(action) {
                    ProgressView().controlSize(.small)
                    Text("Working…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button(action.title + "…") { pendingAction = key(action) }
                        .disabled(action.blockedReason != nil || model.runningAction != nil)
                }
            }
        }
        .controlSize(.small)
    }

    private func confirmation(for action: CleanupAction) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(action.prompt)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button("Cancel") { pendingAction = nil }
                    .keyboardShortcut(.cancelAction)
                Button(action.confirmTitle, role: .destructive) {
                    pendingAction = nil
                    Task { await model.perform(action, owner: owner, suspectID: suspectID) }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
            .controlSize(.small)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
    }

    private func key(_ action: CleanupAction) -> String {
        StorageModel.actionKey(owner: owner, action: action)
    }
}
