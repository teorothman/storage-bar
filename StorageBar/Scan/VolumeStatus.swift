import Foundation

/// Capacity of the volume that holds the home folder. `freeBytes` is what `df` reports:
/// space available right now, without counting what macOS could purge.
struct VolumeStatus: Sendable, Codable, Equatable {
    var totalBytes: Int64
    var freeBytes: Int64

    var usedBytes: Int64 { max(0, totalBytes - freeBytes) }

    static let unknown = VolumeStatus(totalBytes: 0, freeBytes: 0)

    static func read(at url: URL) -> VolumeStatus? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]
        // A fresh URL each time: resource values are cached on the URL object.
        let fresh = URL(fileURLWithPath: url.path)
        guard let values = try? fresh.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacity
        else { return nil }
        return VolumeStatus(totalBytes: Int64(total), freeBytes: Int64(free))
    }
}
