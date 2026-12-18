import SwiftUI

@main
struct StorageBarApp: App {
    @State private var model: StorageModel
    @State private var loginItem: LoginItem

    init() {
        let model = StorageModel()
        let loginItem = LoginItem()
        _model = State(initialValue: model)
        _loginItem = State(initialValue: loginItem)
        LaunchOptions.apply(to: model, loginItem: loginItem)
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: model, loginItem: loginItem)
        } label: {
            MenuBarLabel(freeBytes: model.volume.freeBytes, level: model.level)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Launch arguments for checking a build from the command line. Both scan once,
/// delete nothing, and quit:
///   `StorageBar --report` prints what was found and which cleanups would be offered.
///   `StorageBar --snapshot <folder>` saves pictures of the panel and the menu bar item.
enum LaunchOptions {
    @MainActor
    static func apply(to model: StorageModel, loginItem: LoginItem) {
        let arguments = CommandLine.arguments
        if arguments.contains("--report") {
            Task {
                await model.refresh()
                print(ReportText.render(volume: model.volume, suspects: PanelLayout.visible(model.suspects)))
                exit(0)
            }
        } else if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
            let folder = URL(fileURLWithPath: arguments[index + 1])
            Task {
                await model.refresh()
                await Snapshot.write(to: folder, model: model, loginItem: loginItem)
                exit(0)
            }
        } else if !isHostingTests {
            model.start()
        }
    }

    /// Unit tests run inside the app; they must not start scanning the real disk.
    private static var isHostingTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
