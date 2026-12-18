import Foundation

/// Sizes as text, in the decimal units Finder and System Settings use.
enum ByteText {
    static func string(_ bytes: Int64, locale: Locale = .current) -> String {
        let value = Double(max(bytes, 0))
        let megabytes = (value / 1_000_000).rounded()
        if value < 999_500 {
            return "\(number(value / 1_000, fraction: 0, locale: locale)) KB"
        }
        if megabytes < 1_000 {
            return "\(number(megabytes, fraction: 0, locale: locale)) MB"
        }
        let gigabytes = value / 1_000_000_000
        return "\(number(gigabytes, fraction: gigabytes < 99.95 ? 1 : 0, locale: locale)) GB"
    }

    private static func number(_ value: Double, fraction: Int, locale: Locale) -> String {
        value.formatted(
            .number.precision(.fractionLength(fraction)).grouping(.never).locale(locale))
    }
}

/// How long ago something happened, coarse enough to read at a glance.
enum AgeText {
    static func string(since date: Date, now: Date) -> String {
        let days = Int(now.timeIntervalSince(date) / 86_400)
        switch days {
        case ..<1: return "today"
        case 1: return "yesterday"
        case ..<14: return "\(days) days ago"
        case ..<60: return "\(days / 7) weeks ago"
        default: return "\(days / 30) months ago"
        }
    }

    static func scanned(since date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        switch minutes {
        case ..<1: return "Scanned just now"
        case ..<60: return "Scanned \(minutes) min ago"
        default: return "Scanned \(minutes / 60) h ago"
        }
    }
}

enum CountText {
    /// "1 worktree", "3 worktrees".
    static func string(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    /// "a", "a and b", "a, b and c".
    static func list(_ words: [String]) -> String {
        guard let last = words.last else { return "" }
        if words.count == 1 { return last }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }
}

enum PathText {
    /// "~/Library/Caches" for a path inside the home folder.
    static func abbreviated(_ path: String, home: String) -> String {
        if path == home { return "~" }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
