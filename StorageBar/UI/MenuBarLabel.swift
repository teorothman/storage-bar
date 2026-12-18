import AppKit
import SwiftUI

/// The menu bar item: a drive symbol and the free space. It follows the menu bar's
/// own colour while space is comfortable, and turns orange, then red, as it runs out.
struct MenuBarLabel: View {
    let freeBytes: Int64
    let level: SpaceLevel

    var body: some View {
        Image(nsImage: MenuBarImage.render(text: ByteText.string(freeBytes), level: level))
            .accessibilityLabel("Storage, \(ByteText.string(freeBytes)) free")
    }
}

/// The menu bar shows a template image in its own colour and ignores SwiftUI tints,
/// so the coloured states are drawn into an image that is not a template.
enum MenuBarImage {
    private static let fontSize: CGFloat = 13
    private static let height: CGFloat = 18
    private static let gap: CGFloat = 4

    static func render(text: String, level: SpaceLevel) -> NSImage {
        let color: NSColor
        switch level {
        case .comfortable: color = .black
        case .low: color = .systemOrange
        case .critical: color = .systemRed
        }

        let configuration = NSImage.SymbolConfiguration(pointSize: fontSize, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        let symbol = NSImage(systemSymbolName: "internaldrive.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let symbolSize = symbol?.size ?? .zero
        let textSize = attributed(text, color: color).size()
        let size = NSSize(width: ceil(symbolSize.width + gap + textSize.width), height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            symbol?.draw(in: NSRect(
                x: 0, y: ((size.height - symbolSize.height) / 2).rounded(),
                width: symbolSize.width, height: symbolSize.height))
            attributed(text, color: color).draw(at: NSPoint(
                x: symbolSize.width + gap, y: ((size.height - textSize.height) / 2).rounded()))
            return true
        }
        image.isTemplate = level == .comfortable
        return image
    }

    private static func attributed(_ text: String, color: NSColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .medium),
            .foregroundColor: color,
        ])
    }
}
