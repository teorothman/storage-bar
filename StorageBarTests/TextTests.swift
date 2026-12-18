import Foundation
import Testing
@testable import StorageBar

struct ByteTextTests {
    private let english = Locale(identifier: "en_US")

    @Test func usesDecimalUnitsLikeFinder() {
        #expect(ByteText.string(4_600_000_000, locale: english) == "4.6 GB")
        #expect(ByteText.string(802_024_000, locale: english) == "802 MB")
        #expect(ByteText.string(245_107_195_904, locale: english) == "245 GB")
        #expect(ByteText.string(12_000, locale: english) == "12 KB")
    }

    @Test func movesToTheNextUnitInsteadOfShowingAThousand() {
        #expect(ByteText.string(999_700_000, locale: english) == "1.0 GB")
        #expect(ByteText.string(999_600, locale: english) == "1 MB")
    }

    @Test func followsTheLocaleDecimalSeparator() {
        #expect(ByteText.string(4_600_000_000, locale: Locale(identifier: "sv_SE")) == "4,6 GB")
    }

    @Test func treatsNegativeSizesAsEmpty() {
        #expect(ByteText.string(-5, locale: english) == "0 KB")
    }
}

struct AgeTextTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ago(days: Double) -> Date {
        now.addingTimeInterval(-days * 86_400)
    }

    @Test func describesAgeInDaysWeeksAndMonths() {
        #expect(AgeText.string(since: ago(days: 0.5), now: now) == "today")
        #expect(AgeText.string(since: ago(days: 1.2), now: now) == "yesterday")
        #expect(AgeText.string(since: ago(days: 9), now: now) == "9 days ago")
        #expect(AgeText.string(since: ago(days: 29), now: now) == "4 weeks ago")
        #expect(AgeText.string(since: ago(days: 95), now: now) == "3 months ago")
    }

    @Test func describesWhenTheLastScanRan() {
        #expect(AgeText.scanned(since: now.addingTimeInterval(-20), now: now) == "Scanned just now")
        #expect(AgeText.scanned(since: now.addingTimeInterval(-300), now: now) == "Scanned 5 min ago")
        #expect(AgeText.scanned(since: now.addingTimeInterval(-7_500), now: now) == "Scanned 2 h ago")
    }
}

struct CountTextTests {
    @Test func pluralizes() {
        #expect(CountText.string(1, "worktree") == "1 worktree")
        #expect(CountText.string(37, "worktree") == "37 worktrees")
    }

    @Test func joinsListsTheWayASentenceWould() {
        #expect(CountText.list([]) == "")
        #expect(CountText.list(["_build"]) == "_build")
        #expect(CountText.list(["_build", "deps"]) == "_build and deps")
        #expect(CountText.list(["_build", "deps", "node_modules"]) == "_build, deps and node_modules")
    }
}

struct SpaceLevelTests {
    @Test func warnsBelowFifteenGigabytesAndAlarmsBelowFive() {
        #expect(SpaceLevel(freeBytes: 40_000_000_000) == .comfortable)
        #expect(SpaceLevel(freeBytes: 15_000_000_000) == .comfortable)
        #expect(SpaceLevel(freeBytes: 14_999_999_999) == .low)
        #expect(SpaceLevel(freeBytes: 5_000_000_000) == .low)
        #expect(SpaceLevel(freeBytes: 4_600_000_000) == .critical)
    }
}

struct PathTextTests {
    @Test func shortensPathsInsideTheHomeFolder() {
        #expect(PathText.abbreviated("/Users/someone/Library/Caches", home: "/Users/someone") == "~/Library/Caches")
        #expect(PathText.abbreviated("/Users/someone", home: "/Users/someone") == "~")
        #expect(PathText.abbreviated("/Users/someone-else/x", home: "/Users/someone") == "/Users/someone-else/x")
        #expect(PathText.abbreviated("/opt/homebrew/var", home: "/Users/someone") == "/opt/homebrew/var")
    }
}
