import Foundation

/// Simulator runtimes and Xcode's own folders. Runtime sizes come from `simctl`:
/// a runtime is a disk image that macOS mounts, so walking the mounted volume
/// would report the unpacked size, about twice what the image takes on disk.
struct SimulatorProbe: Probe {
    let id = "simulators"
    let title = "Xcode and simulators"
    let symbol = "iphone"

    private static let xcrun = "/usr/bin/xcrun"

    func scan(in environment: ScanEnvironment) async -> Suspect {
        async let runtimeList = environment.runner.run(Command(
            executable: Self.xcrun, arguments: ["simctl", "runtime", "list", "-j"]))
        async let deviceList = environment.runner.run(Command(
            executable: Self.xcrun, arguments: ["simctl", "list", "devices", "-j"]))

        let runtimes = SimulatorCatalog.runtimes(fromJSON: Data(await runtimeList.output.utf8))
        let devices = SimulatorCatalog.deviceNames(fromJSON: Data(await deviceList.output.utf8))

        var items = runtimes.map { runtimeItem($0, deviceNames: devices[$0.runtimeIdentifier] ?? []) }
        items += folderItems(environment)

        return suspect(
            summary: CountText.string(runtimes.count, "simulator runtime"),
            items: items)
    }

    private func runtimeItem(_ runtime: SimulatorRuntime, deviceNames: [String]) -> Item {
        Item(
            id: "runtime:\(runtime.identifier)",
            title: runtime.title,
            detail: SimulatorCatalog.usageText(deviceNames: deviceNames),
            bytes: runtime.sizeBytes ?? 0,
            actions: [CleanupAction(
                id: "delete-runtime",
                title: "Delete runtime",
                prompt: "Removes the \(runtime.title). \(SimulatorCatalog.usageText(deviceNames: deviceNames)). It can be downloaded again from Xcode › Settings › Components.",
                confirmTitle: "Delete \(ByteText.string(runtime.sizeBytes ?? 0))",
                blockedReason: runtime.deletable == false ? "This runtime ships with Xcode and cannot be deleted on its own." : nil,
                steps: [.deleteSimulatorRuntime(identifier: runtime.identifier)])])
    }

    private func folderItems(_ environment: ScanEnvironment) -> [Item] {
        let developer = environment.home.appending(path: "Library/Developer")
        let derivedData = developer.appending(path: "Xcode/DerivedData")
        let deviceSupport = developer.appending(path: "Xcode/iOS DeviceSupport")
        let archives = developer.appending(path: "Xcode/Archives")
        let devices = developer.appending(path: "CoreSimulator/Devices")
        let dyldCache = URL(fileURLWithPath: "/Library/Developer/CoreSimulator/Caches/dyld")
        let sizer = environment.sizer

        let derivedBytes = sizer.measure(derivedData)
        let supportBytes = sizer.measure(deviceSupport)
        return [
            Item(
                id: derivedData.path, title: "Xcode derived data",
                detail: "Build products and indexes for projects built in Xcode",
                path: derivedData.path, bytes: derivedBytes,
                actions: [CleanupAction(
                    id: "delete-derived-data",
                    title: "Delete derived data",
                    prompt: "Deletes Xcode's DerivedData folder. Xcode rebuilds and reindexes each project the next time it is opened.",
                    confirmTitle: "Delete \(ByteText.string(derivedBytes))",
                    blockedReason: nil,
                    steps: [.removeManagedFolder(path: derivedData.path)])]),
            Item(
                id: deviceSupport.path, title: "iOS device support",
                detail: "Debug symbols copied from connected devices",
                path: deviceSupport.path, bytes: supportBytes,
                actions: [CleanupAction(
                    id: "delete-device-support",
                    title: "Delete device support",
                    prompt: "Deletes the symbols Xcode copied from your devices. Xcode copies them again the next time a device is connected.",
                    confirmTitle: "Delete \(ByteText.string(supportBytes))",
                    blockedReason: nil,
                    steps: [.removeManagedFolder(path: deviceSupport.path)])]),
            Item(
                id: devices.path, title: "Simulator devices",
                detail: "Apps and data installed on each simulator",
                path: devices.path, bytes: sizer.measure(devices),
                actions: [CleanupAction(
                    id: "delete-unavailable",
                    title: "Delete unavailable simulators",
                    prompt: "Runs simctl delete unavailable, which removes simulators whose runtime is no longer installed.",
                    confirmTitle: "Delete unavailable",
                    blockedReason: nil,
                    steps: [.deleteUnavailableSimulators])]),
            Item(
                id: archives.path, title: "Xcode archives",
                detail: "Archived builds. Review them in Xcode › Window › Organizer",
                path: archives.path, bytes: sizer.measure(archives)),
            Item(
                id: dyldCache.path, title: "Simulator system cache",
                detail: "Rebuilt by the simulator when a runtime first boots",
                path: dyldCache.path, bytes: sizer.measure(dyldCache)),
        ]
    }
}
