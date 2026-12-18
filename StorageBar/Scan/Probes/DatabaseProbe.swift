import Foundation

/// Local development databases. Postgres is asked for the size of each database;
/// other servers are reported as the size of their data folder.
struct DatabaseProbe: Probe {
    let id = "databases"
    let title = "Dev databases"
    let symbol = "cylinder.split.1x2"

    func scan(in environment: ScanEnvironment) async -> Suspect {
        var items: [Item] = []
        var actions: [CleanupAction] = []
        var note: String?
        var summary: String?

        let postgresFolder = environment.home.appending(path: "Library/Application Support/Postgres")
        if let tools = PostgresTools.locate() {
            let result = await environment.runner.run(Command(
                executable: tools.psql,
                arguments: ["-h", "localhost", "-d", "postgres", "-At", "-F", "\t", "-c", Databases.sizeQuery],
                environment: ["PGCONNECT_TIMEOUT": "5"],
                timeoutSeconds: 30))
            if result.succeeded {
                let databases = Databases.parse(result.output)
                let worktreeNames = Set(WorktreeLocator.worktrees(in: environment.projectRoots).map(\.name))
                let owned = databases.map { ($0, Databases.owner(of: $0.name, worktreeNames: worktreeNames)) }
                items += owned.map { databaseItem($0.0, owner: $0.1) }
                if let orphanCleanup = orphanCleanup(owned) { actions.append(orphanCleanup) }
                summary = "\(CountText.string(databases.count, "Postgres database"))"
            } else {
                note = "Postgres did not answer, so its data folder is shown as one item. \(result.failureText)"
                items.append(folderItem(postgresFolder, title: "Postgres data folder", environment))
            }
        }

        items.append(folderItem(URL(fileURLWithPath: "/opt/homebrew/var/mysql"), title: "MySQL data folder (Homebrew)", environment))
        for folder in FolderListing.folders(in: URL(fileURLWithPath: "/opt/homebrew/var"))
        where folder.lastPathComponent.hasPrefix("postgres") {
            items.append(folderItem(folder, title: "\(folder.lastPathComponent) data folder (Homebrew)", environment))
        }

        return suspect(summary: summary, note: note, items: items, actions: actions)
    }

    private func databaseItem(_ database: DatabaseSize, owner: DatabaseOwner) -> Item {
        let detail: String?
        switch owner {
        case .worktree(let name): detail = "Worktree \(name) exists"
        case .missingWorktree: detail = "Its worktree is gone"
        case .none: detail = nil
        }
        var actions: [CleanupAction] = []
        if !Databases.isSystem(database.name) {
            actions.append(CleanupAction(
                id: "drop-database",
                title: "Drop database",
                prompt: "Drops \(database.name) and all of its data. This cannot be undone.",
                confirmTitle: "Drop \(ByteText.string(database.bytes))",
                blockedReason: nil,
                steps: [.dropDatabase(name: database.name)]))
        }
        return Item(
            id: "postgres:\(database.name)", title: database.name, detail: detail,
            bytes: database.bytes, actions: actions)
    }

    /// One button for every database whose name points at a worktree that no longer exists.
    private func orphanCleanup(_ owned: [(DatabaseSize, DatabaseOwner)]) -> CleanupAction? {
        let orphans = owned.compactMap { database, owner -> DatabaseSize? in
            if case .missingWorktree = owner { return database }
            return nil
        }
        guard !orphans.isEmpty else { return nil }
        let bytes = orphans.reduce(Int64(0)) { $0 + $1.bytes }
        let names = orphans.sorted { $0.bytes > $1.bytes }.map(\.name)
        let shown = names.prefix(3).joined(separator: ", ")
        let more = names.count > 3 ? " and \(names.count - 3) more" : ""
        return CleanupAction(
            id: "drop-orphans",
            title: "Drop \(CountText.string(orphans.count, "database")) of removed worktrees",
            prompt: "Drops the databases named after worktrees that no longer exist: \(shown)\(more). Their data cannot be recovered.",
            confirmTitle: "Drop \(ByteText.string(bytes))",
            blockedReason: nil,
            steps: names.map { .dropDatabase(name: $0) })
    }

    private func folderItem(_ folder: URL, title: String, _ environment: ScanEnvironment) -> Item {
        Item(id: folder.path, title: title, path: folder.path, bytes: environment.sizer.measure(folder))
    }
}
