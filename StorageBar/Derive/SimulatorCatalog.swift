import Foundation

/// A simulator runtime as `xcrun simctl runtime list -j` describes it.
struct SimulatorRuntime: Sendable, Equatable, Decodable {
    var identifier: String
    var runtimeIdentifier: String
    var version: String
    var build: String?
    var sizeBytes: Int64?
    var deletable: Bool?
    var platformIdentifier: String?

    var title: String {
        let platform: String
        switch platformIdentifier {
        case "com.apple.platform.iphonesimulator": platform = "iOS"
        case "com.apple.platform.watchsimulator": platform = "watchOS"
        case "com.apple.platform.appletvsimulator": platform = "tvOS"
        case "com.apple.platform.xrsimulator": platform = "visionOS"
        default: platform = "Simulator"
        }
        return "\(platform) \(version) runtime"
    }
}

enum SimulatorCatalog {
    /// `simctl runtime list -j` prints a dictionary keyed by runtime identifier.
    static func runtimes(fromJSON data: Data) -> [SimulatorRuntime] {
        let decoded = try? JSONDecoder().decode([String: SimulatorRuntime].self, from: data)
        return (decoded ?? [:]).values.sorted { $0.version > $1.version }
    }

    private struct DeviceList: Decodable {
        struct Device: Decodable {
            var name: String
        }
        var devices: [String: [Device]]
    }

    /// Simulator names per runtime identifier, from `simctl list devices -j`.
    static func deviceNames(fromJSON data: Data) -> [String: [String]] {
        guard let list = try? JSONDecoder().decode(DeviceList.self, from: data) else { return [:] }
        return list.devices.mapValues { $0.map(\.name) }
    }

    static func usageText(deviceNames: [String]) -> String {
        if deviceNames.isEmpty { return "No simulators use it" }
        let shown = deviceNames.prefix(2).joined(separator: ", ")
        let more = deviceNames.count > 2 ? " and \(deviceNames.count - 2) more" : ""
        return "Used by \(shown)\(more)"
    }
}
