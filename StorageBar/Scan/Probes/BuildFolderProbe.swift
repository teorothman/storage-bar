import Foundation

/// Build output and downloaded dependencies in each project's main checkout.
/// Worktrees are measured by `WorktreeProbe`.
struct BuildFolderProbe: Probe {
    let id = "builds"
    let title = "Project build folders"
    let symbol = "hammer"

    func scan(in environment: ScanEnvironment) async -> Suspect {
        let projects = WorktreeLocator.projects(in: environment.projectRoots)
        let items = await projects.concurrentMap(limit: 4) { project in
            item(for: project, environment: environment)
        }
        let found = items.compactMap { $0 }
        return suspect(
            summary: "\(CountText.string(found.count, "project")) with build output",
            items: found)
    }

    private func item(for project: URL, environment: ScanEnvironment) -> Item? {
        let folders = BuildFolderFinder.find(in: project)
        guard !folders.isEmpty else { return nil }

        var bytesByName: [String: Int64] = [:]
        for folder in folders {
            bytesByName[folder.lastPathComponent, default: 0] += environment.sizer.measure(folder)
        }
        let total = bytesByName.values.reduce(0, +)
        let breakdown = bytesByName
            .sorted { $0.value > $1.value }
            .prefix(3)
            .map { "\($0.key) \(ByteText.string($0.value))" }
            .joined(separator: " · ")

        return Item(
            id: project.path,
            title: project.lastPathComponent,
            detail: breakdown,
            path: project.path,
            bytes: total,
            actions: [CleanupAction(
                id: "clean-builds",
                title: "Clean build folders",
                prompt: "Deletes \(BuildFolders.namesText(folders.map(\.path))) in \(project.lastPathComponent)'s main checkout. The next compile or install rebuilds them.",
                confirmTitle: "Delete \(ByteText.string(total))",
                blockedReason: nil,
                steps: folders.map { .removeBuildFolder(path: $0.path) })])
    }
}
