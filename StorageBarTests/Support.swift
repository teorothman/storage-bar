import Foundation
@testable import StorageBar

/// A throwaway folder tree for tests that touch the disk.
struct Scratch {
    let root: URL

    /// The temporary folder is reached through the `/var` symlink, and the file APIs
    /// answer with the real `/private/var` path. Starting from the real path keeps
    /// the paths a test builds equal to the ones the code under test reports.
    init() throws {
        let created = FileManager.default.temporaryDirectory
            .appending(path: "StorageBarTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: created, withIntermediateDirectories: true)
        guard let resolved = realpath(created.path, nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        defer { free(resolved) }
        root = URL(fileURLWithPath: String(cString: resolved))
    }

    func url(_ relative: String) -> URL {
        root.appending(path: relative)
    }

    func write(_ relative: String, bytes: Int = 1) throws {
        let file = url(relative)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 7, count: bytes).write(to: file)
    }

    func exists(_ relative: String) -> Bool {
        FileManager.default.fileExists(atPath: url(relative).path)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// Stands in for the real tools: remembers what it was asked to run.
final class RecordingRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [Command] = []
    private let result: CommandResult

    init(result: CommandResult = CommandResult(status: 0, output: "", errorOutput: "")) {
        self.result = result
    }

    var commands: [Command] {
        lock.withLock { recorded }
    }

    func run(_ command: Command) async -> CommandResult {
        lock.withLock { recorded.append(command) }
        return result
    }
}
