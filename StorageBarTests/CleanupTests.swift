import Foundation
import Testing
@testable import StorageBar

struct CleanupCommandsTests {
    private let postgres = PostgresTools(psql: "/pg/bin/psql", dropdb: "/pg/bin/dropdb")

    @Test func aWorktreeIsRemovedByGitWithoutForce() throws {
        let command = try #require(CleanupCommands.command(
            for: .removeWorktree(repository: "/p/shop", worktree: "/p/shop/.claude/worktrees/a"),
            postgres: nil))

        #expect(command.executable == "/usr/bin/git")
        #expect(command.arguments == ["-C", "/p/shop", "worktree", "remove", "/p/shop/.claude/worktrees/a"])
        #expect(!command.arguments.contains("--force"))
    }

    @Test func aRuntimeIsDeletedBySimctl() throws {
        let command = try #require(CleanupCommands.command(
            for: .deleteSimulatorRuntime(identifier: "BBBB2222"), postgres: nil))

        #expect(command.executable == "/usr/bin/xcrun")
        #expect(command.arguments == ["simctl", "runtime", "delete", "BBBB2222"])
    }

    @Test func aDatabaseIsDroppedByNameAndNeverReadAsAnOption() throws {
        let command = try #require(CleanupCommands.command(
            for: .dropDatabase(name: "--all"), postgres: postgres))

        #expect(command.executable == "/pg/bin/dropdb")
        #expect(command.arguments.suffix(2) == ["--", "--all"])
    }

    @Test func droppingNeedsThePostgresTools() {
        #expect(CleanupCommands.command(for: .dropDatabase(name: "x"), postgres: nil) == nil)
    }

    @Test func folderRemovalIsNotHandedToATool() {
        #expect(CleanupCommands.command(for: .removeBuildFolder(path: "/p/_build"), postgres: postgres) == nil)
        #expect(CleanupCommands.command(for: .removeManagedFolder(path: "/c"), postgres: postgres) == nil)
    }
}

struct CleanerTests {
    private func action(_ steps: [CleanupStep], blocked: String? = nil) -> CleanupAction {
        CleanupAction(
            id: "test", title: "Test", prompt: "", confirmTitle: "Go",
            blockedReason: blocked, steps: steps)
    }

    @Test func deletesABuildFolderBesideItsMarkerAndNothingElse() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("app/mix.exs")
        try scratch.write("app/lib/app.ex")
        try scratch.write("app/_build/dev/app.beam")
        let cleaner = Cleaner(home: scratch.root, runner: RecordingRunner())

        let outcome = await cleaner.perform(action([.removeBuildFolder(path: scratch.url("app/_build").path)]))

        #expect(outcome.succeeded)
        #expect(!scratch.exists("app/_build"))
        #expect(scratch.exists("app/lib/app.ex"))
        #expect(scratch.exists("app/mix.exs"))
    }

    @Test func leavesAFolderAloneWhenItsMarkerIsGone() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("app/_build/dev/app.beam")
        let cleaner = Cleaner(home: scratch.root, runner: RecordingRunner())

        let outcome = await cleaner.perform(action([.removeBuildFolder(path: scratch.url("app/_build").path)]))

        #expect(!outcome.succeeded)
        #expect(scratch.exists("app/_build/dev/app.beam"))
    }

    @Test func leavesSourceFoldersAloneEvenWhenAskedDirectly() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("app/mix.exs")
        try scratch.write("app/lib/app.ex")
        let cleaner = Cleaner(home: scratch.root, runner: RecordingRunner())

        let outcome = await cleaner.perform(action([
            .removeBuildFolder(path: scratch.url("app/lib").path),
            .removeManagedFolder(path: scratch.url("app").path),
        ]))

        #expect(outcome.failures.count == 2)
        #expect(scratch.exists("app/lib/app.ex"))
    }

    @Test func deletesACacheFolder() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("Library/Caches/com.example.app/blob")
        try scratch.write("Library/Caches/com.example.other/blob")
        let cleaner = Cleaner(home: scratch.root, runner: RecordingRunner())

        let outcome = await cleaner.perform(action([
            .removeManagedFolder(path: scratch.url("Library/Caches/com.example.app").path),
        ]))

        #expect(outcome.succeeded)
        #expect(!scratch.exists("Library/Caches/com.example.app"))
        #expect(scratch.exists("Library/Caches/com.example.other/blob"))
    }

    @Test func aFolderThatIsAlreadyGoneCountsAsCleaned() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("app/mix.exs")
        let cleaner = Cleaner(home: scratch.root, runner: RecordingRunner())

        let outcome = await cleaner.perform(action([.removeBuildFolder(path: scratch.url("app/_build").path)]))

        #expect(outcome.succeeded)
    }

    @Test func aBlockedActionDoesNothing() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let runner = RecordingRunner()
        let cleaner = Cleaner(home: scratch.root, runner: runner)

        let outcome = await cleaner.perform(action(
            [.removeWorktree(repository: "/p", worktree: "/p/.claude/worktrees/a")],
            blocked: "3 uncommitted changes."))

        #expect(outcome.failures == ["3 uncommitted changes."])
        #expect(runner.commands.isEmpty)
    }

    @Test func reportsWhatTheToolSaidWhenItRefuses() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let runner = RecordingRunner(result: CommandResult(
            status: 128, output: "",
            errorOutput: "fatal: 'a' contains modified or untracked files, use --force to delete it\n"))
        let cleaner = Cleaner(home: scratch.root, runner: runner)

        let outcome = await cleaner.perform(action(
            [.removeWorktree(repository: "/p", worktree: "/p/.claude/worktrees/a")]))

        #expect(outcome.failures == ["fatal: 'a' contains modified or untracked files, use --force to delete it"])
        #expect(runner.commands.count == 1)
    }

    @Test func runsEveryStepAndCollectsTheFailures() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let runner = RecordingRunner()
        let cleaner = Cleaner(
            home: scratch.root, runner: runner,
            postgres: { PostgresTools(psql: "/pg/psql", dropdb: "/pg/dropdb") })

        let outcome = await cleaner.perform(action([
            .dropDatabase(name: "a_dev_x-1a2b3c"),
            .dropDatabase(name: "b_dev_y-4d5e6f"),
        ]))

        #expect(outcome.succeeded)
        #expect(runner.commands.map(\.arguments.last) == ["a_dev_x-1a2b3c", "b_dev_y-4d5e6f"])
    }
}

struct PanelLayoutTests {
    private func suspect(_ id: String, _ sizes: [Int64], needsAccess: Bool = false) -> Suspect {
        Suspect(
            id: id, title: id, symbol: "circle", needsFullDiskAccess: needsAccess,
            items: sizes.enumerated().map { Item(id: "\(id)-\($0.offset)", title: "item", bytes: $0.element) })
    }

    @Test func showsTheBiggestFirstAndDropsWhatIsTooSmallToMatter() {
        let visible = PanelLayout.visible([
            suspect("small", [2_000_000, 500]),
            suspect("big", [1_000_000, 9_000_000_000, 3_000_000]),
            suspect("empty", [10, 20]),
        ])

        #expect(visible.map(\.id) == ["big", "small"])
        #expect(visible[0].items.map(\.bytes) == [9_000_000_000, 3_000_000, 1_000_000])
        #expect(visible[1].items.map(\.bytes) == [2_000_000])
    }

    @Test func keepsAnEmptySuspectThatIsWaitingForAccess() {
        let visible = PanelLayout.visible([suspect("appdata", [], needsAccess: true)])
        #expect(visible.map(\.id) == ["appdata"])
    }

    @Test func everythingElseIsUsedSpaceNoSuspectExplains() {
        let volume = VolumeStatus(totalBytes: 245_000_000_000, freeBytes: 5_000_000_000)
        let suspects = [suspect("a", [40_000_000_000]), suspect("b", [20_000_000_000])]

        #expect(PanelLayout.untrackedBytes(volume: volume, suspects: suspects) == 180_000_000_000)
        #expect(PanelLayout.untrackedBytes(
            volume: VolumeStatus(totalBytes: 10, freeBytes: 5), suspects: suspects) == 0)
    }

    @Test func theBarHasASliceForEachSuspectThenEverythingElse() {
        let volume = VolumeStatus(totalBytes: 200, freeBytes: 20)
        let segments = PanelLayout.segments(
            volume: volume, suspects: [suspect("a", [100]), suspect("b", [30]), suspect("none", [])])

        #expect(segments.map(\.id) == ["a", "b", "other"])
        #expect(segments.map(\.fraction) == [0.5, 0.15, 0.25])
    }

    @Test func anUnknownVolumeHasNoBar() {
        #expect(PanelLayout.segments(volume: .unknown, suspects: [suspect("a", [100])]).isEmpty)
    }
}
