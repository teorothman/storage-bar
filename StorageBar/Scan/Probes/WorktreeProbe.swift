import Foundation

/// Claude's git worktrees, with how much of each is rebuildable build output.
struct WorktreeProbe: Probe {
    let id = "worktrees"
    let title = "Claude worktrees"
    let symbol = "arrow.triangle.branch"

    private struct Measured: Sendable {
        var worktree: Worktree
        var buildFolders: [String]
        var buildBytes: Int64
        var totalBytes: Int64
        var status: GitStatus?
        var session: ClaudeSession?
        var lastUsed: Date?
    }

    func scan(in environment: ScanEnvironment) async -> Suspect {
        let worktrees = WorktreeLocator.worktrees(in: environment.projectRoots)
        let sessions = ClaudeSessions.load(
            from: environment.home.appending(path: "Library/Application Support/Claude/claude-code-sessions"))
        let measured = await worktrees.concurrentMap(limit: 4) { worktree in
            await measure(worktree, sessions: sessions, environment: environment)
        }

        let projectCount = Set(worktrees.map(\.project)).count
        return suspect(
            summary: "\(CountText.string(worktrees.count, "worktree")) in \(CountText.string(projectCount, "project"))",
            note: "Claude also removes worktrees itself: Settings › System › Storage in the Claude app.",
            items: measured.map { item($0, now: environment.now) },
            actions: idleCleanup(measured, now: environment.now).map { [$0] } ?? [])
    }

    private func measure(
        _ worktree: Worktree, sessions: [ClaudeSession], environment: ScanEnvironment
    ) async -> Measured {
        let buildFolders = BuildFolderFinder.find(in: worktree.url)
        let buildBytes = buildFolders.reduce(Int64(0)) { $0 + environment.sizer.measure($1) }
        let otherBytes = environment.sizer.measure(
            worktree.url, skipping: Set(buildFolders.map(\.path)))

        let result = await environment.runner.run(Command(
            executable: "/usr/bin/git",
            arguments: ["--no-optional-locks", "-C", worktree.url.path, "status", "--porcelain=v2", "--branch"],
            timeoutSeconds: 30))
        let session = ClaudeSessions.session(for: worktree.url.path, in: sessions)

        return Measured(
            worktree: worktree,
            buildFolders: buildFolders.map(\.path),
            buildBytes: buildBytes,
            totalBytes: buildBytes + otherBytes,
            status: result.succeeded ? GitStatus.parse(porcelainV2: result.output) : nil,
            session: session,
            lastUsed: session?.lastActivity ?? FolderListing.modificationDate(of: worktree.url))
    }

    private func item(_ measured: Measured, now: Date) -> Item {
        var actions: [CleanupAction] = []
        if measured.buildBytes >= PanelLayout.minimumItemBytes {
            actions.append(CleanupAction(
                id: "clean-builds",
                title: "Clean build folders",
                prompt: "Deletes \(BuildFolders.namesText(measured.buildFolders)) in this worktree. The next compile or install rebuilds them.",
                confirmTitle: "Delete \(ByteText.string(measured.buildBytes))",
                blockedReason: nil,
                steps: measured.buildFolders.map { .removeBuildFolder(path: $0) }))
        }
        let branch = measured.status?.branch.map { " \($0)" } ?? ""
        actions.append(CleanupAction(
            id: "remove-worktree",
            title: "Remove worktree",
            prompt: "Runs git worktree remove. The branch\(branch) and its commits stay in the repository.",
            confirmTitle: "Remove \(ByteText.string(measured.totalBytes))",
            blockedReason: WorktreeRules.removalBlock(status: measured.status, session: measured.session),
            steps: [.removeWorktree(
                repository: measured.worktree.project.path,
                worktree: measured.worktree.url.path)]))

        return Item(
            id: measured.worktree.url.path,
            title: "\(measured.worktree.projectName) / \(measured.worktree.name)",
            detail: WorktreeRules.detail(session: measured.session, lastUsed: measured.lastUsed, now: now),
            warning: WorktreeRules.warning(status: measured.status),
            path: measured.worktree.url.path,
            bytes: measured.totalBytes,
            lastUsed: measured.lastUsed,
            actions: actions)
    }

    /// One button for the build folders of every worktree nobody has touched in a week.
    private func idleCleanup(_ measured: [Measured], now: Date) -> CleanupAction? {
        let idle = measured.filter {
            $0.buildBytes >= PanelLayout.minimumItemBytes
                && WorktreeRules.isIdle(lastUsed: $0.lastUsed, now: now)
        }
        guard !idle.isEmpty else { return nil }
        let bytes = idle.reduce(Int64(0)) { $0 + $1.buildBytes }
        return CleanupAction(
            id: "clean-idle-builds",
            title: "Clean build folders in \(CountText.string(idle.count, "idle worktree"))",
            prompt: "Deletes build and dependency folders in the \(CountText.string(idle.count, "worktree")) with no activity for a week. Source files, branches and uncommitted changes are left alone, and the next compile or install rebuilds what was deleted.",
            confirmTitle: "Delete \(ByteText.string(bytes))",
            blockedReason: nil,
            steps: idle.flatMap { $0.buildFolders.map { .removeBuildFolder(path: $0) } })
    }
}
