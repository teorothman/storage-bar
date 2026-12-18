import Foundation
import Observation

/// The app's state: free space, the last scan, and the cleanup in progress.
/// Views read it; scanning and cleaning happen off the main actor.
@MainActor
@Observable
final class StorageModel {
    private(set) var volume: VolumeStatus
    private(set) var suspects: [Suspect]
    private(set) var lastScan: Date?
    private(set) var isScanning = false
    /// Key of the cleanup that is running, see `actionKey(owner:action:)`.
    private(set) var runningAction: String?
    /// What went wrong, per cleanup key.
    private(set) var failures: [String: String] = [:]
    /// One line about the last finished cleanup.
    private(set) var notice: String?

    var level: SpaceLevel { SpaceLevel(freeBytes: volume.freeBytes) }

    static let scanInterval: Duration = .seconds(3_600)
    static let volumeInterval: Duration = .seconds(60)
    static let staleAfter: TimeInterval = 600

    private let probes: [any Probe]
    private let cache: ScanCache
    @ObservationIgnored private var timers: [Task<Void, Never>] = []

    static let defaultProbes: [any Probe] = [
        WorktreeProbe(), BuildFolderProbe(), SimulatorProbe(), DatabaseProbe(),
        ClaudeDataProbe(), CacheProbe(), AppDataProbe(),
    ]

    init(probes: [any Probe] = StorageModel.defaultProbes, cache: ScanCache = ScanCache()) {
        self.probes = probes
        self.cache = cache
        let snapshot = cache.load()
        suspects = snapshot?.suspects ?? []
        lastScan = snapshot?.date
        volume = VolumeStatus.read(at: FileManager.default.homeDirectoryForCurrentUser) ?? .unknown
    }

    static func actionKey(owner: String, action: CleanupAction) -> String {
        "\(owner)|\(action.id)"
    }

    /// Starts the two clocks: free space every minute, a full scan every hour.
    func start() {
        timers.append(Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.volumeInterval)
                self?.updateVolume()
            }
        })
        timers.append(Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: Self.scanInterval)
            }
        })
    }

    /// Opening the panel shows the last scan at once and replaces it when it is old.
    func panelOpened() {
        updateVolume()
        let isFresh = lastScan.map { Date.now.timeIntervalSince($0) < Self.staleAfter } ?? false
        if !isFresh {
            Task { await refresh() }
        }
    }

    func refresh() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        let environment = ScanEnvironment.current()
        let probes = probes
        await withTaskGroup(of: Suspect.self) { group in
            for probe in probes {
                group.addTask { await probe.scan(in: environment) }
            }
            for await suspect in group {
                apply(suspect)
            }
        }
        lastScan = .now
        updateVolume()
        cache.save(ScanSnapshot(date: .now, suspects: suspects))
    }

    func perform(_ action: CleanupAction, owner: String, suspectID: String) async {
        guard runningAction == nil else { return }
        let key = Self.actionKey(owner: owner, action: action)
        runningAction = key
        failures[key] = nil
        notice = nil
        let freeBefore = volume.freeBytes

        let environment = ScanEnvironment.current()
        let outcome = await Cleaner(home: environment.home, runner: environment.runner).perform(action)
        if let probe = probes.first(where: { $0.id == suspectID }) {
            apply(await probe.scan(in: environment))
        }
        updateVolume()
        cache.save(ScanSnapshot(date: lastScan ?? .now, suspects: suspects))

        let freed = volume.freeBytes - freeBefore
        if outcome.succeeded {
            notice = freed > PanelLayout.minimumItemBytes ? "Freed \(ByteText.string(freed))" : "Done"
        } else {
            failures[key] = outcome.failures.prefix(3).joined(separator: "\n")
                + (outcome.failures.count > 3 ? "\nand \(outcome.failures.count - 3) more" : "")
        }
        runningAction = nil
    }

    private func apply(_ suspect: Suspect) {
        if let index = suspects.firstIndex(where: { $0.id == suspect.id }) {
            suspects[index] = suspect
        } else {
            suspects.append(suspect)
        }
    }

    private func updateVolume() {
        if let status = VolumeStatus.read(at: FileManager.default.homeDirectoryForCurrentUser) {
            volume = status
        }
    }
}

struct ScanSnapshot: Codable, Sendable {
    var date: Date
    var suspects: [Suspect]
}

/// The last scan on disk, so the panel has numbers the moment the app starts.
struct ScanCache: Sendable {
    var file: URL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/StorageBar/last-scan.json")

    func load() -> ScanSnapshot? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(ScanSnapshot.self, from: data)
    }

    func save(_ snapshot: ScanSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}
