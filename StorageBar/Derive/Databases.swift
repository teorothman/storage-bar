import Foundation

struct DatabaseSize: Sendable, Equatable {
    var name: String
    var bytes: Int64
}

/// Whether a database belongs to a worktree, judged from its name.
enum DatabaseOwner: Sendable, Equatable {
    /// The name ends with the name of a worktree that exists.
    case worktree(String)
    /// The name ends like a Claude worktree name, and no such worktree exists.
    case missingWorktree(String)
    case none
}

enum Databases {
    static let sizeQuery =
        "select datname, pg_database_size(datname) from pg_database where not datistemplate"

    /// Parses `psql -At -F <tab>` rows of name and size.
    static func parse(_ output: String) -> [DatabaseSize] {
        output.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 2, let bytes = Int64(fields[1]) else { return nil }
            return DatabaseSize(name: String(fields[0]), bytes: bytes)
        }
    }

    /// Databases the server itself needs. They are listed and never offered for dropping.
    static func isSystem(_ name: String) -> Bool {
        name == "postgres"
    }

    static func owner(of database: String, worktreeNames: Set<String>) -> DatabaseOwner {
        let existing = worktreeNames
            .filter { database.hasSuffix("_" + $0) }
            .max { $0.count < $1.count }
        if let existing { return .worktree(existing) }
        if let suffix = generatedWorktreeSuffix(of: database) { return .missingWorktree(suffix) }
        return .none
    }

    /// The trailing `some-words-1a2b3c` of a database name, when it looks like the
    /// names Claude gives worktrees: words joined by hyphens, ending in six hex
    /// characters. At least one of the six must be a digit, so an ordinary word made
    /// of the letters a to f ("decade") is not taken for a hash.
    static func generatedWorktreeSuffix(of database: String) -> String? {
        guard let match = database.firstMatch(of: /_([a-z0-9]+(?:-[a-z0-9]+)*-([0-9a-f]{6}))$/) else {
            return nil
        }
        guard match.2.contains(where: \.isNumber) else { return nil }
        return String(match.1)
    }
}
