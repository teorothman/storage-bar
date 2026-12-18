import Foundation

struct Command: Sendable, Equatable {
    var executable: String
    var arguments: [String]
    var environment: [String: String] = [:]
    var timeoutSeconds: Double = 60
}

struct CommandResult: Sendable, Equatable {
    var status: Int32
    var output: String
    var errorOutput: String

    var succeeded: Bool { status == 0 }

    /// The first line the tool wrote about a failure, for showing next to the button.
    var failureText: String {
        let text = errorOutput.isEmpty ? output : errorOutput
        return text.split(separator: "\n").first.map(String.init) ?? "Exited with status \(status)."
    }
}

protocol CommandRunning: Sendable {
    func run(_ command: Command) async -> CommandResult
}

/// Runs a tool and collects what it printed. A tool that outlives its timeout is terminated.
struct ProcessRunner: CommandRunning {
    func run(_ command: Command) async -> CommandResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: Self.runBlocking(command))
            }
        }
    }

    private final class Buffer: @unchecked Sendable {
        var data = Data()
    }

    private static func runBlocking(_ command: Command) -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.executable)
        process.arguments = command.arguments
        if !command.environment.isEmpty {
            process.environment = ProcessInfo.processInfo.environment
                .merging(command.environment) { _, new in new }
        }
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return CommandResult(status: -1, output: "", errorOutput: error.localizedDescription)
        }

        let timeout = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global(qos: .utility)
            .asyncAfter(deadline: .now() + command.timeoutSeconds, execute: timeout)

        // Both pipes are drained at once so a chatty tool cannot stall on a full pipe.
        let errorBuffer = Buffer()
        let errorHandle = errorPipe.fileHandleForReading
        let reading = DispatchGroup()
        DispatchQueue.global(qos: .utility).async(group: reading) {
            errorBuffer.data = errorHandle.readDataToEndOfFile()
        }
        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        reading.wait()
        process.waitUntilExit()
        timeout.cancel()

        return CommandResult(
            status: process.terminationStatus,
            output: String(decoding: outputData, as: UTF8.self),
            errorOutput: String(decoding: errorBuffer.data, as: UTF8.self))
    }
}
