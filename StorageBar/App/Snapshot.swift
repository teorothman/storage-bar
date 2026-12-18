import AppKit
import SwiftUI

/// Renders the panel and the menu bar item to PNG files, for looking at a build
/// without clicking through it:
///   `StorageBar --snapshot build/snapshots`
/// The panel is drawn from a real scan, in the states a user moves through: closed,
/// a suspect open with a row selected, and a cleanup waiting for confirmation.
@MainActor
enum Snapshot {
    static func write(to folder: URL, model: StorageModel, loginItem: LoginItem) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let suspects = PanelLayout.visible(model.suspects)

        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            await render(
                PanelView(model: model, loginItem: loginItem),
                appearance: appearance, to: folder.appending(path: "panel-closed-\(name).png"))
        }

        if let suspect = suspects.first(where: { $0.items.contains { !$0.actions.isEmpty } }),
           let item = suspect.items.first(where: { !$0.actions.isEmpty }),
           let action = item.actions.first(where: { $0.blockedReason == nil }) {
            await render(
                PanelView(model: model, loginItem: loginItem, expanded: [suspect.id], selectedItem: item.id),
                appearance: .aqua, to: folder.appending(path: "panel-open.png"))
            await render(
                PanelView(
                    model: model, loginItem: loginItem, expanded: [suspect.id], selectedItem: item.id,
                    pendingAction: StorageModel.actionKey(owner: item.id, action: action)),
                appearance: .darkAqua, to: folder.appending(path: "panel-confirm.png"))
        }

        if let blocked = suspects.lazy.flatMap(\.items).first(where: { $0.warning != nil }),
           let suspect = suspects.first(where: { $0.items.contains(blocked) }) {
            await render(
                PanelView(model: model, loginItem: loginItem, expanded: [suspect.id], selectedItem: blocked.id),
                appearance: .aqua, to: folder.appending(path: "panel-blocked.png"))
        }

        let levels: [(String, Int64)] = [
            ("comfortable", 64_000_000_000), ("low", 9_400_000_000), ("critical", 3_100_000_000),
        ]
        for (name, bytes) in levels {
            let image = MenuBarImage.render(text: ByteText.string(bytes), level: SpaceLevel(freeBytes: bytes))
            await render(
                Image(nsImage: image).padding(6),
                appearance: .aqua, to: folder.appending(path: "menubar-\(name).png"))
        }
    }

    /// Hosts the view in a window that is never shown, lets layout settle, and
    /// saves what the view draws.
    private static func render(_ view: some View, appearance: NSAppearance.Name, to file: URL) async {
        // The view draws its own backdrop: a view is captured without its window's.
        let hosting = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        hosting.appearance = NSAppearance(named: appearance)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = hosting

        // The list reports its height after the first layout pass, and the panel
        // then resizes to fit it.
        for _ in 0..<3 {
            hosting.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(150))
            window.setContentSize(hosting.fittingSize)
        }
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()

        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
}
