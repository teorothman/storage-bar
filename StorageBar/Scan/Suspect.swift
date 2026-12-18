import Foundation

/// One category of disk usage, shown as a section in the panel.
struct Suspect: Identifiable, Sendable, Codable, Equatable {
    let id: String
    var title: String
    var symbol: String
    var summary: String?
    var note: String?
    var needsFullDiskAccess = false
    var items: [Item] = []
    var actions: [CleanupAction] = []

    var bytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
}

/// One thing inside a suspect: a worktree, a database, a cache folder.
struct Item: Identifiable, Sendable, Codable, Equatable {
    let id: String
    var title: String
    var detail: String?
    var warning: String?
    var path: String?
    var bytes: Int64
    var lastUsed: Date?
    var actions: [CleanupAction] = []
}

/// A cleanup the user can confirm. `blockedReason` disables it and says why.
struct CleanupAction: Identifiable, Sendable, Codable, Equatable {
    let id: String
    var title: String
    var prompt: String
    var confirmTitle: String
    var blockedReason: String?
    var steps: [CleanupStep]
}

/// What a cleanup does, as meaning rather than as a shell command. `Cleaner` decides
/// how each step is carried out and checks it again right before doing it.
enum CleanupStep: Sendable, Codable, Equatable {
    case removeBuildFolder(path: String)
    case removeManagedFolder(path: String)
    case removeWorktree(repository: String, worktree: String)
    case deleteSimulatorRuntime(identifier: String)
    case deleteUnavailableSimulators
    case dropDatabase(name: String)
}
