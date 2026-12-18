import Foundation
import Testing
@testable import StorageBar

struct BuildFoldersTests {
    @Test func aFolderCountsOnlyBesideItsMarkerFile() {
        #expect(BuildFolders.isRegenerable("_build", siblings: ["mix.exs", "lib"]))
        #expect(BuildFolders.isRegenerable("deps", siblings: ["mix.exs"]))
        #expect(BuildFolders.isRegenerable("node_modules", siblings: ["package.json"]))
        #expect(BuildFolders.isRegenerable("Pods", siblings: ["Podfile"]))
        #expect(BuildFolders.isRegenerable("build", siblings: ["build.gradle.kts"]))

        #expect(!BuildFolders.isRegenerable("_build", siblings: ["package.json"]))
        #expect(!BuildFolders.isRegenerable("deps", siblings: []))
        #expect(!BuildFolders.isRegenerable("build", siblings: ["project.yml", "README.md"]))
    }

    @Test func derivedDataNeedsNoMarker() {
        #expect(BuildFolders.isRegenerable("DerivedData", siblings: []))
    }

    @Test func ordinaryFoldersNeverCount() {
        #expect(!BuildFolders.isRegenerable("lib", siblings: ["mix.exs"]))
        #expect(!BuildFolders.isRegenerable("src", siblings: ["package.json"]))
    }

    @Test func namesEachKindOfFolderOnce() {
        let text = BuildFolders.namesText(["/p/_build", "/p/deps", "/p/assets/node_modules", "/p/apps/a/node_modules"])
        #expect(text == "_build, deps and node_modules")
    }
}

struct RemovalPolicyTests {
    private let home = "/Users/someone"

    @Test func allowsABuildFolderInsideHomeBesideItsMarker() {
        #expect(RemovalPolicy.allowsBuildFolder(
            "/Users/someone/projects/app/_build", home: home, siblings: ["mix.exs"]))
    }

    @Test func refusesWhenTheMarkerIsGone() {
        #expect(!RemovalPolicy.allowsBuildFolder(
            "/Users/someone/projects/app/_build", home: home, siblings: []))
    }

    @Test func refusesOutsideHome() {
        #expect(!RemovalPolicy.allowsBuildFolder("/opt/app/_build", home: home, siblings: ["mix.exs"]))
        #expect(!RemovalPolicy.allowsBuildFolder(
            "/Users/someone/projects/../../other/_build", home: home, siblings: ["mix.exs"]))
    }

    @Test func refusesFoldersThatAreNotBuildOutput() {
        #expect(!RemovalPolicy.allowsBuildFolder(
            "/Users/someone/projects/app/lib", home: home, siblings: ["mix.exs"]))
    }

    @Test func managedFoldersAreXcodeFoldersAndDirectCacheChildren() {
        #expect(RemovalPolicy.allowsManagedFolder("/Users/someone/Library/Developer/Xcode/DerivedData", home: home))
        #expect(RemovalPolicy.allowsManagedFolder("/Users/someone/Library/Developer/Xcode/iOS DeviceSupport", home: home))
        #expect(RemovalPolicy.allowsManagedFolder("/Users/someone/Library/Caches/com.spotify.client", home: home))
    }

    @Test func managedFoldersExcludeEverythingElse() {
        #expect(!RemovalPolicy.allowsManagedFolder("/Users/someone/Library/Caches", home: home))
        #expect(!RemovalPolicy.allowsManagedFolder("/Users/someone/Library/Caches/a/b", home: home))
        #expect(!RemovalPolicy.allowsManagedFolder("/Users/someone/Library/Caches/../Mail", home: home))
        #expect(!RemovalPolicy.allowsManagedFolder("/Users/someone/Library/Developer/Xcode/Archives", home: home))
        #expect(!RemovalPolicy.allowsManagedFolder("/Users/someone/Documents", home: home))
    }
}

struct BuildFolderFinderTests {
    @Test func findsBuildFoldersAndStaysOutOfHiddenOnes() throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("mix.exs")
        try scratch.write("_build/dev/app.beam")
        try scratch.write("deps/phoenix/mix.exs")
        try scratch.write("deps/phoenix/_build/x")
        try scratch.write("lib/deps/not-dependencies.ex")
        try scratch.write("assets/package.json")
        try scratch.write("assets/node_modules/left-pad/index.js")
        try scratch.write(".claude/worktrees/feature/mix.exs")
        try scratch.write(".claude/worktrees/feature/_build/dev/app.beam")

        let found = BuildFolderFinder.find(in: scratch.root)
            .map { $0.path.replacingOccurrences(of: scratch.root.path + "/", with: "") }
            .sorted()

        #expect(found == ["_build", "assets/node_modules", "deps"])
    }

    @Test func doesNotFollowSymlinks() throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("shared/deps/phoenix/mix.exs")
        try scratch.write("app/mix.exs")
        try FileManager.default.createSymbolicLink(
            at: scratch.url("app/deps"), withDestinationURL: scratch.url("shared/deps"))

        #expect(BuildFolderFinder.find(in: scratch.url("app")).isEmpty)
    }
}

struct DirectorySizerTests {
    @Test func addsUpFilesAndLeavesOutSkippedFolders() throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("src/a.ex", bytes: 10_000)
        try scratch.write("_build/big.beam", bytes: 200_000)
        let sizer = DirectorySizer()

        let source = sizer.measure(scratch.url("src"))
        let build = sizer.measure(scratch.url("_build"))
        #expect(source >= 10_000)
        #expect(build >= 200_000)
        #expect(sizer.measure(scratch.root) == source + build)
        #expect(sizer.measure(scratch.root, skipping: [scratch.url("_build").path]) == source)
    }

    @Test func measuresASingleFileAndIgnoresMissingPaths() throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("one.bin", bytes: 50_000)
        let sizer = DirectorySizer()

        #expect(sizer.measure(scratch.url("one.bin")) >= 50_000)
        #expect(sizer.measure(scratch.url("missing")) == 0)
    }

    @Test func doesNotCountWhatASymlinkPointsAt() throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        try scratch.write("real/data.bin", bytes: 100_000)
        try FileManager.default.createSymbolicLink(
            at: scratch.url("link"), withDestinationURL: scratch.url("real"))

        #expect(DirectorySizer().measure(scratch.url("link")) == 0)
    }
}
