import Foundation
import Testing
@testable import StorageBar

struct GitStatusTests {
    @Test func readsBranchUpstreamAndChanges() {
        let output = """
        # branch.oid 0123456789abcdef0123456789abcdef01234567
        # branch.head claude/fix-login
        # branch.upstream origin/claude/fix-login
        # branch.ab +2 -0
        1 .M N... 100644 100644 100644 aaa bbb lib/app.ex
        ? notes.txt
        """
        let status = GitStatus.parse(porcelainV2: output)

        #expect(status.branch == "claude/fix-login")
        #expect(status.hasUpstream)
        #expect(status.ahead == 2)
        #expect(status.changedFiles == 2)
        #expect(!status.isClean)
    }

    @Test func aWorktreeWithOnlyHeadersIsClean() {
        let status = GitStatus.parse(porcelainV2: "# branch.oid abc\n# branch.head main\n")

        #expect(status.isClean)
        #expect(!status.hasUpstream)
        #expect(status.ahead == 0)
    }

    @Test func aDetachedHeadHasNoBranch() {
        #expect(GitStatus.parse(porcelainV2: "# branch.head (detached)\n").branch == nil)
    }
}

struct ClaudeSessionsTests {
    private func session(_ directory: String, archived: Bool, activity: TimeInterval, title: String = "") -> ClaudeSession {
        ClaudeSession(
            title: title, directory: directory, isArchived: archived,
            lastActivity: Date(timeIntervalSince1970: activity))
    }

    @Test func decodesTheFieldsItNeedsAndIgnoresTheRest() throws {
        let json = """
        {"title": "Fix login redirect", "cwd": "/p/shop/.claude/worktrees/a", "isArchived": true,
         "lastActivityAt": 1785491169655, "model": "x", "prs": []}
        """
        let decoded = try #require(ClaudeSessions.decode(Data(json.utf8)))

        #expect(decoded.title == "Fix login redirect")
        #expect(decoded.directory == "/p/shop/.claude/worktrees/a")
        #expect(decoded.isArchived)
        #expect(decoded.lastActivity == Date(timeIntervalSince1970: 1_785_491_169.655))
    }

    @Test func aRecordWithoutAFolderIsNotASession() {
        #expect(ClaudeSessions.decode(Data(#"{"title": "No folder"}"#.utf8)) == nil)
        #expect(ClaudeSessions.decode(Data("not json".utf8)) == nil)
    }

    @Test func aRecordThatDoesNotSayArchivedCountsAsOpen() throws {
        let decoded = try #require(ClaudeSessions.decode(Data(#"{"cwd": "/p"}"#.utf8)))
        #expect(!decoded.isArchived)
    }

    @Test func anOpenSessionSpeaksForTheFolderEvenWhenAnArchivedOneIsNewer() {
        let sessions = [
            session("/w", archived: true, activity: 300, title: "newer, archived"),
            session("/w", archived: false, activity: 100, title: "older, open"),
            session("/other", archived: false, activity: 900, title: "elsewhere"),
        ]
        #expect(ClaudeSessions.session(for: "/w", in: sessions)?.title == "older, open")
    }

    @Test func amongArchivedSessionsTheLatestWins() {
        let sessions = [
            session("/w", archived: true, activity: 100, title: "first"),
            session("/w", archived: true, activity: 300, title: "last"),
        ]
        #expect(ClaudeSessions.session(for: "/w", in: sessions)?.title == "last")
        #expect(ClaudeSessions.session(for: "/none", in: sessions) == nil)
    }

    @Test func loadsSessionRecordsFromNestedFolders() throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try FileManager.default.createDirectory(at: scratch.url("a/b"), withIntermediateDirectories: true)
        try Data(#"{"cwd": "/w", "title": "One"}"#.utf8).write(to: scratch.url("a/b/local_1.json"))
        try Data(#"{"scheduledTasks": []}"#.utf8).write(to: scratch.url("a/b/scheduled-tasks.json"))

        #expect(ClaudeSessions.load(from: scratch.root).map(\.title) == ["One"])
    }
}

struct WorktreeRulesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let clean = GitStatus(branch: "claude/x")
    private let dirty = GitStatus(branch: "claude/x", changedFiles: 3)

    private func session(archived: Bool) -> ClaudeSession {
        ClaudeSession(title: "Triage", directory: "/w", isArchived: archived, lastActivity: nil)
    }

    @Test func aCleanWorktreeWithoutAnOpenSessionMayBeRemoved() {
        #expect(WorktreeRules.removalBlock(status: clean, session: nil) == nil)
        #expect(WorktreeRules.removalBlock(status: clean, session: session(archived: true)) == nil)
    }

    @Test func uncommittedChangesBlockRemoval() {
        let reason = WorktreeRules.removalBlock(status: dirty, session: session(archived: true))
        #expect(reason == "3 uncommitted changes. Commit or discard them first.")
    }

    @Test func anOpenSessionBlocksRemoval() {
        let reason = WorktreeRules.removalBlock(status: clean, session: session(archived: false))
        #expect(reason == "Held by an open Claude session. Archive it in Claude first.")
    }

    @Test func aFolderGitDoesNotKnowBlocksRemoval() {
        #expect(WorktreeRules.removalBlock(status: nil, session: nil) != nil)
    }

    @Test func idleMeansUntouchedForMoreThanAWeek() {
        #expect(WorktreeRules.isIdle(lastUsed: now.addingTimeInterval(-8 * 86_400), now: now))
        #expect(!WorktreeRules.isIdle(lastUsed: now.addingTimeInterval(-6 * 86_400), now: now))
        #expect(!WorktreeRules.isIdle(lastUsed: nil, now: now))
    }

    @Test func detailNamesTheSessionItsStateAndItsAge() {
        let lastUsed = now.addingTimeInterval(-29 * 86_400)
        #expect(WorktreeRules.detail(session: session(archived: true), lastUsed: lastUsed, now: now)
            == "Triage · archived · 4 weeks ago")
        #expect(WorktreeRules.detail(session: session(archived: false), lastUsed: nil, now: now)
            == "Triage · open session")
        #expect(WorktreeRules.detail(session: nil, lastUsed: lastUsed, now: now)
            == "no session · 4 weeks ago")
    }

    @Test func warnsOnlyAboutUncommittedChanges() {
        #expect(WorktreeRules.warning(status: dirty) == "3 uncommitted changes")
        #expect(WorktreeRules.warning(status: clean) == nil)
        #expect(WorktreeRules.warning(status: nil) == nil)
    }
}

struct SimulatorCatalogTests {
    private let runtimesJSON = """
    {
      "AAAA1111": {
        "build": "24B91016s", "deletable": true, "identifier": "AAAA1111",
        "platformIdentifier": "com.apple.platform.iphonesimulator",
        "runtimeIdentifier": "com.apple.CoreSimulator.SimRuntime.iOS-27-2",
        "sizeBytes": 8338867041, "state": "Ready", "version": "27.2"
      },
      "BBBB2222": {
        "build": "22F77", "deletable": true, "identifier": "BBBB2222",
        "platformIdentifier": "com.apple.platform.iphonesimulator",
        "runtimeIdentifier": "com.apple.CoreSimulator.SimRuntime.iOS-18-5",
        "sizeBytes": 8837333817, "state": "Ready", "version": "18.5"
      }
    }
    """

    @Test func readsRuntimesWithTheirSizeOnDisk() {
        let runtimes = SimulatorCatalog.runtimes(fromJSON: Data(runtimesJSON.utf8))

        #expect(runtimes.map(\.title) == ["iOS 27.2 runtime", "iOS 18.5 runtime"])
        #expect(runtimes.map(\.sizeBytes) == [8_338_867_041, 8_837_333_817])
        #expect(runtimes.first?.identifier == "AAAA1111")
    }

    @Test func unreadableOutputMeansNoRuntimes() {
        #expect(SimulatorCatalog.runtimes(fromJSON: Data("xcrun: error".utf8)).isEmpty)
    }

    @Test func listsSimulatorNamesPerRuntime() {
        let json = """
        {"devices": {
          "com.apple.CoreSimulator.SimRuntime.iOS-18-5": [],
          "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [{"name": "iPhone Duo", "udid": "3812", "state": "Shutdown"}]
        }}
        """
        let names = SimulatorCatalog.deviceNames(fromJSON: Data(json.utf8))

        #expect(names["com.apple.CoreSimulator.SimRuntime.iOS-27-2"] == ["iPhone Duo"])
        #expect(names["com.apple.CoreSimulator.SimRuntime.iOS-18-5"] == [])
    }

    @Test func saysWhichSimulatorsUseARuntime() {
        #expect(SimulatorCatalog.usageText(deviceNames: []) == "No simulators use it")
        #expect(SimulatorCatalog.usageText(deviceNames: ["iPhone Duo"]) == "Used by iPhone Duo")
        #expect(SimulatorCatalog.usageText(deviceNames: ["A", "B", "C", "D"]) == "Used by A, B and 2 more")
    }
}

struct DatabasesTests {
    @Test func parsesNameAndSizeRows() {
        let output = "shop_test\t279969283\nblog_dev\t109051904\nbroken row\n"

        #expect(Databases.parse(output) == [
            DatabaseSize(name: "shop_test", bytes: 279_969_283),
            DatabaseSize(name: "blog_dev", bytes: 109_051_904),
        ])
    }

    @Test func aDatabaseNamedAfterAnExistingWorktreeBelongsToIt() {
        let owner = Databases.owner(
            of: "blog_dev_import-old-posts-b31352",
            worktreeNames: ["import-old-posts-b31352", "quiet-harbor"])
        #expect(owner == .worktree("import-old-posts-b31352"))
    }

    @Test func worktreeNamesWithoutAHashAreMatchedToo() {
        let owner = Databases.owner(of: "notes_dev_signup-flow", worktreeNames: ["signup-flow"])
        #expect(owner == .worktree("signup-flow"))
    }

    @Test func aGeneratedNameWithoutItsWorktreeIsMissingIt() {
        let owner = Databases.owner(
            of: "blog_app_dev_weekly-report-layout-4b5ca9", worktreeNames: ["quiet-harbor"])
        #expect(owner == .missingWorktree("weekly-report-layout-4b5ca9"))
    }

    @Test func ordinaryDatabasesBelongToNoWorktree() {
        #expect(Databases.owner(of: "shop_dev", worktreeNames: []) == .none)
        #expect(Databases.owner(of: "shop_test_walk-invoices", worktreeNames: []) == .none)
        #expect(Databases.owner(of: "shop_test9", worktreeNames: []) == .none)
    }

    @Test func aWordMadeOfHexLettersIsNotAHash() {
        #expect(Databases.generatedWorktreeSuffix(of: "stats_dev_last-decade") == nil)
        #expect(Databases.generatedWorktreeSuffix(of: "stats_dev_last-de3ade") == "last-de3ade")
    }

    @Test func theServerDatabaseIsNeverOfferedForDropping() {
        #expect(Databases.isSystem("postgres"))
        #expect(!Databases.isSystem("shop_dev"))
    }
}
