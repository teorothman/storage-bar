import Foundation

/// The Claude desktop app's own data. Shown for context; Claude manages it.
struct ClaudeDataProbe: Probe {
    let id = "claude"
    let title = "Claude app data"
    let symbol = "sparkles"

    private static let names = [
        "vm_bundles": "Virtual machine bundle",
        "projects": "Conversation history",
        "claude-code": "Claude Code",
        "claude-code-vm": "Claude Code for the VM",
        "claude-code-sessions": "Session records",
    ]

    func scan(in environment: ScanEnvironment) async -> Suspect {
        let folders = [
            environment.home.appending(path: "Library/Application Support/Claude"),
            environment.home.appending(path: ".claude"),
        ]
        let entries = folders.flatMap { FolderListing.entries(in: $0) }
        let items = await entries.concurrentMap(limit: 4) { entry in
            Item(
                id: entry.path,
                title: Self.names[entry.lastPathComponent] ?? entry.lastPathComponent,
                detail: PathText.abbreviated(entry.deletingLastPathComponent().path, home: environment.home.path),
                path: entry.path,
                bytes: environment.sizer.measure(entry))
        }
        return suspect(
            note: "Managed by Claude. Shrink it from Settings › System › Storage in the Claude app.",
            items: items)
    }
}

/// Cache folders. The ones in `~/Library/Caches` can be deleted; tool caches in
/// the home folder are listed for a look.
struct CacheProbe: Probe {
    let id = "caches"
    let title = "Caches"
    let symbol = "tray.full"

    private static let toolCaches = [".npm", ".cache", ".hex", ".expo", ".gradle", ".cocoapods", ".agent-browser"]

    func scan(in environment: ScanEnvironment) async -> Suspect {
        let caches = FolderListing.entries(in: environment.home.appending(path: "Library/Caches"))
        let appItems = await caches.concurrentMap(limit: 4) { entry in
            let bytes = environment.sizer.measure(entry)
            return Item(
                id: entry.path, title: entry.lastPathComponent, path: entry.path, bytes: bytes,
                actions: [CleanupAction(
                    id: "delete-cache",
                    title: "Delete cache",
                    prompt: "Deletes the cache folder \(entry.lastPathComponent). The app that owns it fills it again as needed. Quit that app first if it is running.",
                    confirmTitle: "Delete \(ByteText.string(bytes))",
                    blockedReason: nil,
                    steps: [.removeManagedFolder(path: entry.path)])])
        }
        let toolItems = Self.toolCaches.map { name in
            let folder = environment.home.appending(path: name)
            return Item(
                id: folder.path, title: "~/\(name)", detail: "Tool cache in your home folder",
                path: folder.path, bytes: environment.sizer.measure(folder))
        }
        return suspect(items: appItems + toolItems)
    }
}

/// What other apps keep in the Library. Sandboxed apps' containers, Mail and
/// Messages can only be measured with Full Disk Access.
struct AppDataProbe: Probe {
    let id = "appdata"
    let title = "Other app data"
    let symbol = "square.stack.3d.up"

    /// Measured by other probes.
    private static let tracked: Set<String> = ["Claude", "Postgres"]

    func scan(in environment: ScanEnvironment) async -> Suspect {
        let library = environment.home.appending(path: "Library")
        var entries = FolderListing.entries(in: library.appending(path: "Application Support"))
            .filter { !Self.tracked.contains($0.lastPathComponent) }

        let hasAccess = FullDiskAccess.isGranted(home: environment.home)
        if hasAccess {
            entries += FolderListing.entries(in: library.appending(path: "Containers"))
            entries += FolderListing.entries(in: library.appending(path: "Group Containers"))
            entries += [library.appending(path: "Mail"), library.appending(path: "Messages")]
        }

        let items = await entries.concurrentMap(limit: 4) { entry in
            Item(
                id: entry.path,
                title: entry.lastPathComponent,
                detail: PathText.abbreviated(entry.deletingLastPathComponent().path, home: environment.home.path),
                path: entry.path,
                bytes: environment.sizer.measure(entry))
        }
        return suspect(
            note: hasAccess ? nil : "App containers, Mail and Messages are hidden from StorageBar until it has Full Disk Access.",
            needsFullDiskAccess: !hasAccess,
            items: items)
    }
}
