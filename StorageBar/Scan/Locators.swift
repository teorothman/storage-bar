import Foundation

struct Worktree: Sendable, Equatable {
    var project: URL
    var url: URL

    var name: String { url.lastPathComponent }
    var projectName: String { project.lastPathComponent }
}

enum FolderListing {
    /// Direct children that are real folders (not symlinks), hidden ones included.
    static func folders(in directory: URL) -> [URL] {
        entries(in: directory).filter { isFolder($0) }
    }

    /// Every direct child, files and folders, without following symlinks.
    static func entries(in directory: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        let found = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys, options: [])
        return (found ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func isFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        return values?.isDirectory == true && values?.isSymbolicLink != true
    }

    static func modificationDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }
}

enum WorktreeLocator {
    /// Visible project folders directly under the roots.
    static func projects(in roots: [URL]) -> [URL] {
        roots.flatMap { FolderListing.folders(in: $0) }
            .filter { !$0.lastPathComponent.hasPrefix(".") }
    }

    /// Claude keeps a project's worktrees in `<project>/.claude/worktrees/<name>`.
    static func worktrees(in roots: [URL]) -> [Worktree] {
        projects(in: roots).flatMap { project in
            FolderListing.folders(in: project.appending(path: ".claude/worktrees"))
                .map { Worktree(project: project, url: $0) }
        }
    }
}

enum BuildFolderFinder {
    static let maxDepth = 5

    /// Build and dependency folders below `root`, by the rules in `BuildFolders`.
    /// The search stops at a match, and stays out of hidden folders, so a project's
    /// `.claude/worktrees` and `.git` are never entered.
    static func find(in root: URL) -> [URL] {
        var found: [URL] = []
        collect(root, depth: 1, into: &found)
        return found
    }

    private static func collect(_ directory: URL, depth: Int, into found: inout [URL]) {
        let entries = FolderListing.entries(in: directory)
        let siblings = Set(entries.map(\.lastPathComponent))
        for entry in entries where FolderListing.isFolder(entry) {
            let name = entry.lastPathComponent
            if BuildFolders.isRegenerable(name, siblings: siblings) {
                found.append(entry)
            } else if !name.hasPrefix("."), depth < maxDepth {
                collect(entry, depth: depth + 1, into: &found)
            }
        }
    }
}

struct PostgresTools: Sendable, Equatable {
    var psql: String
    var dropdb: String

    static let binFolders = [
        "/Applications/Postgres.app/Contents/Versions/latest/bin",
        "/opt/homebrew/bin",
        "/usr/local/bin",
    ]

    static func locate() -> PostgresTools? {
        for folder in binFolders {
            let tools = PostgresTools(psql: folder + "/psql", dropdb: folder + "/dropdb")
            if FileManager.default.isExecutableFile(atPath: tools.psql),
               FileManager.default.isExecutableFile(atPath: tools.dropdb) {
                return tools
            }
        }
        return nil
    }
}

enum FullDiskAccess {
    /// The user's TCC database can only be opened with Full Disk Access, and trying
    /// to open it does not raise a permission prompt.
    static func isGranted(home: URL) -> Bool {
        let database = home.appending(path: "Library/Application Support/com.apple.TCC/TCC.db")
        guard let handle = try? FileHandle(forReadingFrom: database) else { return false }
        try? handle.close()
        return true
    }
}
