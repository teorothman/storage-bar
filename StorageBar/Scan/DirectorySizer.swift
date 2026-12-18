import Foundation

/// Adds up the space files occupy on disk. Symlinks are not followed. A file with
/// several hard links is counted once per link, and APFS clones are counted in full,
/// so the total can exceed what deleting the folder frees.
struct DirectorySizer: Sendable {
    private static let keys: [URLResourceKey] = [
        .isRegularFileKey, .isDirectoryKey, .totalFileAllocatedSizeKey,
    ]

    /// Bytes under `root`. Directories whose path is in `skipping` are left out
    /// together with everything below them.
    func measure(_ root: URL, skipping: Set<String> = []) -> Int64 {
        let keySet = Set(Self.keys)
        if let values = try? root.resourceValues(forKeys: keySet.union([.isSymbolicLinkKey])) {
            if values.isSymbolicLink == true { return 0 }
            if values.isRegularFile == true { return Int64(values.totalFileAllocatedSize ?? 0) }
        }
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: Self.keys, options: [],
            errorHandler: { _, _ in true })
        else { return 0 }

        var total: Int64 = 0
        var finished = false
        while !finished {
            // The enumerator hands out autoreleased URLs; draining in batches keeps a
            // walk over a million files from holding them all.
            autoreleasepool {
                for _ in 0..<1_024 {
                    guard let url = enumerator.nextObject() as? URL else {
                        finished = true
                        return
                    }
                    guard let values = try? url.resourceValues(forKeys: keySet) else { continue }
                    if values.isDirectory == true {
                        if !skipping.isEmpty, skipping.contains(url.path) {
                            enumerator.skipDescendants()
                        }
                    } else if values.isRegularFile == true {
                        total += Int64(values.totalFileAllocatedSize ?? 0)
                    }
                }
            }
        }
        return total
    }
}
