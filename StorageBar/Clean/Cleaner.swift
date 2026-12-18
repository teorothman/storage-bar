import Foundation

struct CleanupOutcome: Sendable, Equatable {
    var failures: [String] = []

    var succeeded: Bool { failures.isEmpty }
}

/// The tool each cleanup step hands its work to. Deleting a worktree, a simulator
/// runtime or a database is left to git, simctl and dropdb, which refuse when the
/// thing is in use or holds uncommitted work.
enum CleanupCommands {
    static func command(for step: CleanupStep, postgres: PostgresTools?) -> Command? {
        switch step {
        case .removeWorktree(let repository, let worktree):
            return Command(
                executable: "/usr/bin/git",
                arguments: ["-C", repository, "worktree", "remove", worktree],
                timeoutSeconds: 120)
        case .deleteSimulatorRuntime(let identifier):
            return Command(
                executable: "/usr/bin/xcrun",
                arguments: ["simctl", "runtime", "delete", identifier],
                timeoutSeconds: 300)
        case .deleteUnavailableSimulators:
            return Command(
                executable: "/usr/bin/xcrun",
                arguments: ["simctl", "delete", "unavailable"],
                timeoutSeconds: 120)
        case .dropDatabase(let name):
            guard let postgres else { return nil }
            return Command(
                executable: postgres.dropdb,
                arguments: ["-h", "localhost", "--if-exists", "--", name],
                environment: ["PGCONNECT_TIMEOUT": "5"],
                timeoutSeconds: 60)
        case .removeBuildFolder, .removeManagedFolder:
            return nil
        }
    }
}

/// Carries out a confirmed cleanup. Every step is checked again here, against the
/// disk as it is now, so a stale scan cannot delete something that has changed.
struct Cleaner: Sendable {
    var home: URL
    var runner: any CommandRunning
    var postgres: @Sendable () -> PostgresTools? = PostgresTools.locate

    func perform(_ action: CleanupAction) async -> CleanupOutcome {
        if let reason = action.blockedReason {
            return CleanupOutcome(failures: [reason])
        }
        var outcome = CleanupOutcome()
        for step in action.steps {
            if let failure = await perform(step) {
                outcome.failures.append(failure)
            }
        }
        return outcome
    }

    private func perform(_ step: CleanupStep) async -> String? {
        switch step {
        case .removeBuildFolder(let path):
            let parent = URL(fileURLWithPath: path).deletingLastPathComponent().path
            let siblings = Set((try? FileManager.default.contentsOfDirectory(atPath: parent)) ?? [])
            guard RemovalPolicy.allowsBuildFolder(path, home: home.path, siblings: siblings) else {
                return "Left \(path) alone: it no longer looks like a build folder."
            }
            return remove(path)
        case .removeManagedFolder(let path):
            guard RemovalPolicy.allowsManagedFolder(path, home: home.path) else {
                return "Left \(path) alone: it is not a cache or Xcode folder."
            }
            return remove(path)
        case .removeWorktree, .deleteSimulatorRuntime, .deleteUnavailableSimulators, .dropDatabase:
            guard let command = CleanupCommands.command(for: step, postgres: postgres()) else {
                return "The Postgres command line tools were not found."
            }
            let result = await runner.run(command)
            return result.succeeded ? nil : result.failureText
        }
    }

    /// A folder that is already gone counts as removed.
    private func remove(_ path: String) -> String? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        do {
            try FileManager.default.removeItem(atPath: path)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
