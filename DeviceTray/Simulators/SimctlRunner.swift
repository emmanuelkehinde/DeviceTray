import Foundation

/// A simctl command that changes a simulator and has no output we need.
enum SimctlCommand: Equatable, Sendable {
    case boot(udid: String)
    case shutdown(udid: String)
    case openURL(udid: String, url: URL)
    /// With a nil bundle ID, simctl reads "Simulator Target Bundle" from the payload.
    case push(udid: String, bundleID: String?, payload: URL)
    case setLocation(udid: String, latitude: Double, longitude: Double)
    case clearLocation(udid: String)
    /// Writes a PNG of the simulator's screen to `path`.
    case screenshot(udid: String, path: URL)
    /// Replaces the status bar's time, battery and signal with fixed values.
    case overrideStatusBar(udid: String, values: StatusBarOverride)
    /// Removes every status bar override.
    case clearStatusBar(udid: String)

    /// Arguments passed to `xcrun`.
    var arguments: [String] {
        switch self {
        case .boot(let udid):
            return ["simctl", "boot", udid]
        case .shutdown(let udid):
            return ["simctl", "shutdown", udid]
        case .openURL(let udid, let url):
            return ["simctl", "openurl", udid, url.absoluteString]
        case .push(let udid, let bundleID, let payload):
            return ["simctl", "push", udid] + (bundleID.map { [$0] } ?? []) + [payload.path]
        case .setLocation(let udid, let latitude, let longitude):
            return ["simctl", "location", udid, "set", "\(SimulatorLocation.format(latitude)),\(SimulatorLocation.format(longitude))"]
        case .clearLocation(let udid):
            return ["simctl", "location", udid, "clear"]
        case .screenshot(let udid, let path):
            return ["simctl", "io", udid, "screenshot", "--type=png", path.path]
        case .overrideStatusBar(let udid, let values):
            return ["simctl", "status_bar", udid, "override"] + values.arguments
        case .clearStatusBar(let udid):
            return ["simctl", "status_bar", udid, "clear"]
        }
    }
}

/// Runs `xcrun simctl`. Tests replace this with a fake.
protocol SimctlRunning: Sendable {
    /// Returns the raw JSON from `xcrun simctl list devices --json`.
    func listDevicesJSON() async throws -> Data

    /// Runs `command` and throws if simctl exits with a non-zero status.
    func perform(_ command: SimctlCommand) async throws
}

enum SimctlError: LocalizedError, Equatable {
    case couldNotLaunch(String)
    case failed(status: Int32, message: String)

    var errorDescription: String? {
        switch self {
        case .couldNotLaunch(let reason):
            return "Could not run xcrun: \(reason)"
        case .failed(let status, let message):
            let detail = message.isEmpty ? "" : ": \(message)"
            return "simctl failed with exit code \(status)\(detail)"
        }
    }
}

struct SimctlRunner: SimctlRunning {
    func listDevicesJSON() async throws -> Data {
        // Process blocks, so run it off the main actor.
        try await Task.detached { try Self.run(["simctl", "list", "devices", "--json"]) }.value
    }

    func perform(_ command: SimctlCommand) async throws {
        let arguments = command.arguments
        _ = try await Task.detached { try Self.run(arguments) }.value
    }

    private static func run(_ arguments: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = arguments

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors

        do {
            try process.run()
        } catch {
            throw SimctlError.couldNotLaunch(error.localizedDescription)
        }

        // Read stderr on another thread so a full pipe cannot block the child.
        nonisolated(unsafe) var errorData = Data()
        let errorRead = DispatchGroup()
        errorRead.enter()
        DispatchQueue.global().async {
            errorData = errors.fileHandleForReading.readDataToEndOfFile()
            errorRead.leave()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        errorRead.wait()

        guard process.terminationStatus == 0 else {
            let message = String(decoding: errorData, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw SimctlError.failed(status: process.terminationStatus, message: message)
        }
        return data
    }
}
