import Foundation

/// Shapes scan results for the panel: what is worth showing, in which order,
/// and how the capacity bar is divided.
enum PanelLayout {
    static let minimumItemBytes: Int64 = 1_000_000
    static let otherSegmentID = "other"

    struct Segment: Identifiable, Equatable {
        let id: String
        var fraction: Double
    }

    /// Biggest first, without items too small to matter. A suspect with nothing
    /// left is dropped unless it is waiting for Full Disk Access.
    static func visible(_ suspects: [Suspect]) -> [Suspect] {
        suspects
            .map { suspect in
                var shown = suspect
                shown.items = suspect.items
                    .filter { $0.bytes >= minimumItemBytes }
                    .sorted { $0.bytes > $1.bytes }
                return shown
            }
            .filter { !$0.items.isEmpty || $0.needsFullDiskAccess }
            .sorted { $0.bytes > $1.bytes }
    }

    /// Used space no suspect accounts for: the system, apps, documents.
    static func untrackedBytes(volume: VolumeStatus, suspects: [Suspect]) -> Int64 {
        max(0, volume.usedBytes - suspects.reduce(0) { $0 + $1.bytes })
    }

    /// The capacity bar from left to right: each suspect, then everything else.
    /// What remains of the bar is free space.
    static func segments(volume: VolumeStatus, suspects: [Suspect]) -> [Segment] {
        guard volume.totalBytes > 0 else { return [] }
        let total = Double(volume.totalBytes)
        var segments = suspects
            .filter { $0.bytes > 0 }
            .map { Segment(id: $0.id, fraction: Double($0.bytes) / total) }
        let other = untrackedBytes(volume: volume, suspects: suspects)
        if other > 0 {
            segments.append(Segment(id: otherSegmentID, fraction: Double(other) / total))
        }
        return segments
    }
}

/// The scan as plain text, for `StorageBar --report`.
enum ReportText {
    static func render(volume: VolumeStatus, suspects: [Suspect], itemLimit: Int = 8) -> String {
        var lines = [
            "\(ByteText.string(volume.freeBytes)) free of \(ByteText.string(volume.totalBytes))",
        ]
        for suspect in suspects {
            lines.append("")
            lines.append("\(suspect.title): \(ByteText.string(suspect.bytes))" + (suspect.summary.map { " (\($0))" } ?? ""))
            if let note = suspect.note { lines.append("  note: \(note)") }
            for action in suspect.actions {
                lines.append("  [\(action.confirmTitle)] \(action.title)")
            }
            for item in suspect.items.prefix(itemLimit) {
                lines.append("  \(ByteText.string(item.bytes))  \(item.title)" + (item.detail.map { " · \($0)" } ?? ""))
                if let warning = item.warning { lines.append("      ! \(warning)") }
                for action in item.actions {
                    let state = action.blockedReason.map { "blocked: \($0)" } ?? action.confirmTitle
                    lines.append("      [\(action.title)] \(state)")
                }
            }
            if suspect.items.count > itemLimit {
                lines.append("  and \(suspect.items.count - itemLimit) more")
            }
        }
        lines.append("")
        lines.append("Everything else: \(ByteText.string(PanelLayout.untrackedBytes(volume: volume, suspects: suspects)))")
        return lines.joined(separator: "\n")
    }
}
