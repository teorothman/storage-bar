import Foundation

/// How worried the menu bar item should look.
enum SpaceLevel: Sendable, Equatable {
    case comfortable
    case low
    case critical

    static let lowBelow: Int64 = 15_000_000_000
    static let criticalBelow: Int64 = 5_000_000_000

    init(freeBytes: Int64) {
        if freeBytes < Self.criticalBelow {
            self = .critical
        } else if freeBytes < Self.lowBelow {
            self = .low
        } else {
            self = .comfortable
        }
    }
}
