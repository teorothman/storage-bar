import SwiftUI

enum SuspectStyle {
    /// One colour per suspect, shared by its icon and its slice of the capacity bar.
    /// Orange and red are kept for the low-space warning.
    static func color(for id: String) -> Color {
        switch id {
        case "worktrees": .blue
        case "builds": .indigo
        case "simulators": .purple
        case "databases": .teal
        case "claude": .pink
        case "caches": .green
        case "appdata": .brown
        default: .gray.opacity(0.55)
        }
    }

    static func color(for level: SpaceLevel) -> Color {
        switch level {
        case .comfortable: .primary
        case .low: .orange
        case .critical: .red
        }
    }
}

/// The whole disk as one bar: a slice per suspect, grey for everything else,
/// and the empty end is free space.
struct CapacityBar: View {
    let segments: [PanelLayout.Segment]

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 1) {
                ForEach(segments) { segment in
                    Rectangle()
                        .fill(SuspectStyle.color(for: segment.id))
                        .frame(width: max(0, proxy.size.width * segment.fraction - 1))
                }
                Spacer(minLength: 0)
            }
            .background(Color.primary.opacity(0.08))
        }
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// Highlights a row under the pointer or while it is open.
private struct RowBackground: ViewModifier {
    let isActive: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(isActive ? 0.08 : isHovered ? 0.05 : 0))
                    .padding(.horizontal, 6))
            .onHover { isHovered = $0 }
    }
}

/// The coloured square that carries a suspect's symbol.
private struct SymbolTile: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(color, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }
}

struct SuspectRow: View {
    let suspect: Suspect
    let isExpanded: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                SymbolTile(symbol: suspect.symbol, color: SuspectStyle.color(for: suspect.id))
                VStack(alignment: .leading, spacing: 1) {
                    Text(suspect.title)
                        .font(.body.weight(.medium))
                    if let summary = suspect.summary {
                        Text(summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text(ByteText.string(suspect.bytes))
                    .font(.body)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(RowBackground(isActive: false))
        .accessibilityHint(isExpanded ? "Collapses the list" : "Shows what is inside")
    }
}

struct ItemRow: View {
    let item: Item
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.callout)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let detail = item.detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(isSelected ? 3 : 1)
                    }
                    if let warning = item.warning {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 8)
                Text(ByteText.string(item.bytes))
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 48)
            .padding(.trailing, 14)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(RowBackground(isActive: isSelected))
    }
}

/// Used space that belongs to no suspect.
struct OtherRow: View {
    let bytes: Int64

    var body: some View {
        HStack(spacing: 10) {
            SymbolTile(symbol: "ellipsis", color: SuspectStyle.color(for: PanelLayout.otherSegmentID))
            VStack(alignment: .leading, spacing: 1) {
                Text("Everything else")
                    .font(.body.weight(.medium))
                Text("macOS, apps and files StorageBar does not watch")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(ByteText.string(bytes))
                .font(.body)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }
}
