import Foundation

/// A Code session as the Claude desktop app records it. Only used to label a
/// worktree with its session and to tell whether that session is still open.
struct ClaudeSession: Sendable, Equatable {
    var title: String
    var directory: String
    var isArchived: Bool
    var lastActivity: Date?
}

enum ClaudeSessions {
    private struct Record: Decodable {
        var title: String?
        var cwd: String?
        var isArchived: Bool?
        var lastActivityAt: Double?
    }

    static func decode(_ data: Data) -> ClaudeSession? {
        guard let record = try? JSONDecoder().decode(Record.self, from: data),
              let directory = record.cwd
        else { return nil }
        return ClaudeSession(
            title: record.title ?? "",
            directory: directory,
            isArchived: record.isArchived ?? false,
            lastActivity: record.lastActivityAt.map { Date(timeIntervalSince1970: $0 / 1_000) })
    }

    /// Reads every `local_*.json` session record below the app's sessions folder.
    static func load(from folder: URL) -> [ClaudeSession] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: nil, options: [],
            errorHandler: { _, _ in true })
        else { return [] }
        var sessions: [ClaudeSession] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            guard name.hasPrefix("local_"), name.hasSuffix(".json"),
                  let data = try? Data(contentsOf: url),
                  let session = decode(data)
            else { continue }
            sessions.append(session)
        }
        return sessions
    }

    /// The session that speaks for a folder: an open one wins over archived ones,
    /// then the most recently active.
    static func session(for directory: String, in sessions: [ClaudeSession]) -> ClaudeSession? {
        let matches = sessions.filter { $0.directory == directory }
        let open = matches.filter { !$0.isArchived }
        return latest(open) ?? latest(matches)
    }

    private static func latest(_ sessions: [ClaudeSession]) -> ClaudeSession? {
        sessions.max { ($0.lastActivity ?? .distantPast) < ($1.lastActivity ?? .distantPast) }
    }
}

/// Rules and wording for a worktree row.
enum WorktreeRules {
    static let idleAfter: TimeInterval = 7 * 86_400

    /// Why the worktree must not be removed, or nil when it may be.
    static func removalBlock(status: GitStatus?, session: ClaudeSession?) -> String? {
        guard let status else {
            return "Git does not list this folder as a worktree."
        }
        if !status.isClean {
            return "\(CountText.string(status.changedFiles, "uncommitted change")). Commit or discard them first."
        }
        if let session, !session.isArchived {
            return "Held by an open Claude session. Archive it in Claude first."
        }
        return nil
    }

    static func isIdle(lastUsed: Date?, now: Date) -> Bool {
        guard let lastUsed else { return false }
        return now.timeIntervalSince(lastUsed) > idleAfter
    }

    static func detail(session: ClaudeSession?, lastUsed: Date?, now: Date) -> String {
        var parts: [String] = []
        if let session {
            if !session.title.isEmpty { parts.append(session.title) }
            parts.append(session.isArchived ? "archived" : "open session")
        } else {
            parts.append("no session")
        }
        if let lastUsed {
            parts.append(AgeText.string(since: lastUsed, now: now))
        }
        return parts.joined(separator: " · ")
    }

    static func warning(status: GitStatus?) -> String? {
        guard let status, !status.isClean else { return nil }
        return CountText.string(status.changedFiles, "uncommitted change")
    }
}
