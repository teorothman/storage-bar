import SwiftUI

/// The panel under the menu bar item: free space, the suspects by size, and
/// the cleanup for whatever row is open.
struct PanelView: View {
    let model: StorageModel
    let loginItem: LoginItem

    @State private var expandedSuspects: Set<String>
    @State private var selectedItem: String?
    @State private var pendingAction: String?
    @State private var listHeight: CGFloat = 260

    private static let maxListHeight: CGFloat = 480

    /// The panel opens closed. The other arguments let `Snapshot` draw a later state.
    init(
        model: StorageModel,
        loginItem: LoginItem,
        expanded: Set<String> = [],
        selectedItem: String? = nil,
        pendingAction: String? = nil
    ) {
        self.model = model
        self.loginItem = loginItem
        _expandedSuspects = State(initialValue: expanded)
        _selectedItem = State(initialValue: selectedItem)
        _pendingAction = State(initialValue: pendingAction)
    }

    var body: some View {
        let suspects = PanelLayout.visible(model.suspects)
        VStack(spacing: 0) {
            HeaderView(model: model, suspects: suspects)
            Divider()
            ScrollView {
                VStack(spacing: 0) {
                    if suspects.isEmpty {
                        Text(model.isScanning ? "Measuring your disk…" : "Nothing measured yet.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 80)
                    }
                    ForEach(suspects) { suspect in
                        section(for: suspect)
                    }
                    if !suspects.isEmpty {
                        OtherRow(bytes: PanelLayout.untrackedBytes(volume: model.volume, suspects: suspects))
                    }
                }
                .padding(.vertical, 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
            .frame(height: min(listHeight, Self.maxListHeight))
            Divider()
            FooterView(loginItem: loginItem)
        }
        .frame(width: 420)
        .onAppear { model.panelOpened() }
    }

    @ViewBuilder
    private func section(for suspect: Suspect) -> some View {
        let isExpanded = expandedSuspects.contains(suspect.id)
        SuspectRow(suspect: suspect, isExpanded: isExpanded) {
            toggle(suspect.id)
        }
        if isExpanded {
            VStack(alignment: .leading, spacing: 0) {
                if let note = suspect.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 48)
                        .padding(.trailing, 14)
                        .padding(.vertical, 4)
                }
                if suspect.needsFullDiskAccess {
                    Button("Open Privacy & Security Settings") { PrivacySettings.openFullDiskAccess() }
                        .controlSize(.small)
                        .padding(.leading, 48)
                        .padding(.vertical, 4)
                }
                if !suspect.actions.isEmpty {
                    ActionBar(
                        owner: suspect.id, suspectID: suspect.id, path: nil,
                        actions: suspect.actions, model: model, pendingAction: $pendingAction)
                        .padding(.leading, 48)
                        .padding(.trailing, 14)
                        .padding(.vertical, 6)
                }
                ForEach(suspect.items) { item in
                    ItemRow(item: item, isSelected: selectedItem == item.id) {
                        selectedItem = selectedItem == item.id ? nil : item.id
                        pendingAction = nil
                    }
                    if selectedItem == item.id {
                        ActionBar(
                            owner: item.id, suspectID: suspect.id, path: item.path,
                            actions: item.actions, model: model, pendingAction: $pendingAction)
                            .padding(.leading, 48)
                            .padding(.trailing, 14)
                            .padding(.top, 2)
                            .padding(.bottom, 8)
                    }
                }
            }
            .padding(.bottom, 6)
        }
    }

    private func toggle(_ id: String) {
        if expandedSuspects.contains(id) {
            expandedSuspects.remove(id)
        } else {
            expandedSuspects.insert(id)
        }
        pendingAction = nil
    }
}

private struct HeaderView: View {
    let model: StorageModel
    let suspects: [Suspect]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(ByteText.string(model.volume.freeBytes))
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(SuspectStyle.color(for: model.level))
                Text("free of \(ByteText.string(model.volume.totalBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await model.refresh() }
                } label: {
                    if model.isScanning {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.borderless)
                .disabled(model.isScanning)
                .help("Scan now")
                .accessibilityLabel("Scan now")
            }
            CapacityBar(segments: PanelLayout.segments(volume: model.volume, suspects: suspects))
                .frame(height: 10)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(status(now: context.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func status(now: Date) -> String {
        if model.isScanning { return "Measuring…" }
        var parts: [String] = []
        if let notice = model.notice { parts.append(notice) }
        if let lastScan = model.lastScan { parts.append(AgeText.scanned(since: lastScan, now: now)) }
        return parts.isEmpty ? "Not scanned yet" : parts.joined(separator: " · ")
    }
}

private struct FooterView: View {
    let loginItem: LoginItem

    var body: some View {
        HStack {
            Toggle("Launch at login", isOn: Binding(
                get: { loginItem.isEnabled },
                set: { loginItem.setEnabled($0) }))
                .toggleStyle(.checkbox)
            if let error = loginItem.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(1)
            }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
        }
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

enum PrivacySettings {
    static func openFullDiskAccess() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(url)
    }
}
