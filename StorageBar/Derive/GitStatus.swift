import Foundation

/// What `git status --porcelain=v2 --branch` says about a worktree.
struct GitStatus: Sendable, Equatable {
    var branch: String?
    var hasUpstream = false
    var ahead = 0
    /// Modified, staged and untracked files. Ignored files are not listed by git.
    var changedFiles = 0

    var isClean: Bool { changedFiles == 0 }

    static func parse(porcelainV2 output: String) -> GitStatus {
        var status = GitStatus()
        for line in output.split(separator: "\n") {
            if line.hasPrefix("# branch.head ") {
                let name = line.dropFirst("# branch.head ".count)
                status.branch = name == "(detached)" ? nil : String(name)
            } else if line.hasPrefix("# branch.upstream ") {
                status.hasUpstream = true
            } else if line.hasPrefix("# branch.ab ") {
                let parts = line.split(separator: " ")
                if parts.count >= 3, let ahead = Int(parts[2].dropFirst()) {
                    status.ahead = ahead
                }
            } else if !line.hasPrefix("#") {
                status.changedFiles += 1
            }
        }
        return status
    }
}
