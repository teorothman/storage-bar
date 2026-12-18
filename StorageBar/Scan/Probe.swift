import Foundation

/// Measures one suspect. Probes only read; cleanup goes through `Cleaner`.
protocol Probe: Sendable {
    var id: String { get }
    var title: String { get }
    var symbol: String { get }
    func scan(in environment: ScanEnvironment) async -> Suspect
}

extension Probe {
    func suspect(
        summary: String? = nil,
        note: String? = nil,
        needsFullDiskAccess: Bool = false,
        items: [Item],
        actions: [CleanupAction] = []
    ) -> Suspect {
        Suspect(
            id: id, title: title, symbol: symbol, summary: summary, note: note,
            needsFullDiskAccess: needsFullDiskAccess, items: items, actions: actions)
    }
}

/// Everything a probe needs from the outside world.
struct ScanEnvironment: Sendable {
    var home: URL
    var projectRoots: [URL]
    var runner: any CommandRunning
    var sizer: DirectorySizer
    var now: Date

    /// Project roots come from `defaults write app.storagebar projectRoots -array ~/projects ~/work`.
    static func current(defaults: UserDefaults = .standard) -> ScanEnvironment {
        let configured = defaults.stringArray(forKey: "projectRoots") ?? ["~/projects"]
        return ScanEnvironment(
            home: FileManager.default.homeDirectoryForCurrentUser,
            projectRoots: configured.map { URL(fileURLWithPath: NSString(string: $0).expandingTildeInPath) },
            runner: ProcessRunner(),
            sizer: DirectorySizer(),
            now: .now)
    }
}

extension Sequence where Element: Sendable {
    /// Maps in order with at most `limit` transforms running at once.
    func concurrentMap<T: Sendable>(
        limit: Int,
        _ transform: @escaping @Sendable (Element) async -> T
    ) async -> [T] {
        let elements = Array(self)
        return await withTaskGroup(of: (Int, T).self, returning: [T].self) { group in
            var results = [T?](repeating: nil, count: elements.count)
            var next = 0
            func startNext() {
                guard next < elements.count else { return }
                let index = next
                next += 1
                group.addTask { (index, await transform(elements[index])) }
            }
            for _ in 0..<Swift.max(1, limit) { startNext() }
            while let (index, value) = await group.next() {
                results[index] = value
                startNext()
            }
            return results.compactMap { $0 }
        }
    }
}
