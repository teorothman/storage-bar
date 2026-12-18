import Foundation

/// Which folders are build output or downloaded dependencies that a tool recreates.
/// A folder only counts when the file that proves it sits next to it: `_build` beside
/// `mix.exs`, `node_modules` beside `package.json`. The same rule decides what the
/// scanner reports and what the cleaner is willing to delete.
enum BuildFolders {
    struct Rule: Sendable {
        let name: String
        /// Any one of these beside the folder is enough. Empty means the name alone is.
        let markers: [String]
    }

    static let rules: [Rule] = [
        Rule(name: "_build", markers: ["mix.exs"]),
        Rule(name: "deps", markers: ["mix.exs"]),
        Rule(name: ".elixir_ls", markers: ["mix.exs"]),
        Rule(name: "node_modules", markers: ["package.json"]),
        Rule(name: "Pods", markers: ["Podfile"]),
        Rule(name: ".build", markers: ["Package.swift"]),
        Rule(name: "build", markers: ["Podfile", "build.gradle", "build.gradle.kts"]),
        Rule(name: ".gradle", markers: ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"]),
        Rule(name: "DerivedData", markers: []),
    ]

    static func isRegenerable(_ name: String, siblings: Set<String>) -> Bool {
        guard let rule = rules.first(where: { $0.name == name }) else { return false }
        return rule.markers.isEmpty || rule.markers.contains(where: siblings.contains)
    }

    /// "_build, deps and node_modules" for a list of folder paths, each name once.
    static func namesText(_ paths: [String]) -> String {
        var seen = Set<String>()
        let names = paths
            .map { URL(fileURLWithPath: $0).lastPathComponent }
            .filter { seen.insert($0).inserted }
        return CountText.list(names)
    }
}

/// What the cleaner may delete without asking a tool to do it.
enum RemovalPolicy {
    /// A build folder inside the home folder, with its marker file still beside it.
    static func allowsBuildFolder(_ path: String, home: String, siblings: Set<String>) -> Bool {
        let target = standardized(path)
        guard target.hasPrefix(standardized(home) + "/") else { return false }
        let name = target.split(separator: "/").last.map(String.init) ?? ""
        return BuildFolders.isRegenerable(name, siblings: siblings)
    }

    /// Folders macOS or Xcode refill on their own: Xcode's derived data and device
    /// support, and the direct children of `~/Library/Caches`.
    static func allowsManagedFolder(_ path: String, home: String) -> Bool {
        let home = standardized(home)
        let target = standardized(path)
        let xcode = home + "/Library/Developer/Xcode/"
        if target == xcode + "DerivedData" || target == xcode + "iOS DeviceSupport" {
            return true
        }
        let caches = home + "/Library/Caches/"
        guard target.hasPrefix(caches) else { return false }
        let child = target.dropFirst(caches.count)
        return !child.isEmpty && !child.contains("/")
    }

    /// The path with `.`, `..` and doubled separators resolved, so a path cannot name
    /// one folder and reach another. Worked out from the text alone: Foundation's own
    /// standardizing consults the disk and answers differently for a missing path.
    private static func standardized(_ path: String) -> String {
        var parts: [Substring] = []
        for part in path.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": parts = Array(parts.dropLast())
            default: parts.append(part)
            }
        }
        return "/" + parts.joined(separator: "/")
    }
}
