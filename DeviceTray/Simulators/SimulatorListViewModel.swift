import Foundation
import Observation

@MainActor
@Observable
final class SimulatorListViewModel {
    private(set) var groups: [RuntimeGroup] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    /// Simulators with a boot, shutdown, link or push still running.
    private(set) var busySimulatorIDs: Set<String> = []
    /// The last failed action. The list stays visible while this is set.
    private(set) var actionErrorMessage: String?
    /// Confirms the last action that has no visible result, such as a push.
    /// Only one of this and `actionErrorMessage` is set at a time.
    private(set) var actionSuccessMessage: String?

    /// The last chosen push payload file, kept in UserDefaults.
    var pushPayloadPath: String {
        didSet { defaults.set(pushPayloadPath, forKey: DefaultsKey.pushPayloadPath) }
    }
    /// The last bundle ID entered for a push, kept in UserDefaults.
    var pushBundleID: String {
        didSet { defaults.set(pushBundleID, forKey: DefaultsKey.pushBundleID) }
    }

    /// The last latitude typed for a simulated location, kept in UserDefaults.
    var locationLatitude: String {
        didSet { defaults.set(locationLatitude, forKey: DefaultsKey.locationLatitude) }
    }
    /// The last longitude typed for a simulated location, kept in UserDefaults.
    var locationLongitude: String {
        didSet { defaults.set(locationLongitude, forKey: DefaultsKey.locationLongitude) }
    }

    /// The folder screenshots are saved to, kept in UserDefaults. Starts as the Desktop.
    var screenshotFolderPath: String {
        didSet { defaults.set(screenshotFolderPath, forKey: DefaultsKey.screenshotFolderPath) }
    }

    @ObservationIgnored private let runner: any SimctlRunning
    @ObservationIgnored private let openSimulatorApp: @MainActor () -> Void
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let pasteboard: any ImagePasteboard
    @ObservationIgnored private let files: any ScreenshotFileSystem
    @ObservationIgnored private let now: () -> Date

    enum DefaultsKey {
        static let pushPayloadPath = "pushPayloadPath"
        static let pushBundleID = "pushBundleID"
        static let locationLatitude = "locationLatitude"
        static let locationLongitude = "locationLongitude"
        static let screenshotFolderPath = "screenshotFolderPath"
    }

    init(
        runner: any SimctlRunning = SimctlRunner(),
        openSimulatorApp: @escaping @MainActor () -> Void = SimulatorApp.open,
        defaults: UserDefaults = .standard,
        pasteboard: any ImagePasteboard = SystemPasteboard(),
        files: any ScreenshotFileSystem = DiskScreenshotFileSystem(),
        now: @escaping () -> Date = Date.init
    ) {
        self.runner = runner
        self.openSimulatorApp = openSimulatorApp
        self.defaults = defaults
        self.pasteboard = pasteboard
        self.files = files
        self.now = now
        pushPayloadPath = defaults.string(forKey: DefaultsKey.pushPayloadPath) ?? ""
        pushBundleID = defaults.string(forKey: DefaultsKey.pushBundleID) ?? ""
        locationLatitude = defaults.string(forKey: DefaultsKey.locationLatitude) ?? ""
        locationLongitude = defaults.string(forKey: DefaultsKey.locationLongitude) ?? ""
        screenshotFolderPath = defaults.string(forKey: DefaultsKey.screenshotFolderPath) ?? files.defaultFolder.path
    }

    /// Loads the simulator list. Does nothing if a load is already running.
    /// On failure the previous list is cleared and `errorMessage` is set.
    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let data = try await runner.listDevicesJSON()
            groups = try SimulatorListParser.groups(from: data)
        } catch {
            groups = []
            errorMessage = error.localizedDescription
        }
    }

    func isBusy(_ simulator: Simulator) -> Bool {
        busySimulatorIDs.contains(simulator.id)
    }

    /// Boots `simulator`, opens Simulator.app if the boot worked, then reloads the list.
    func boot(_ simulator: Simulator) async {
        if await perform(.boot(udid: simulator.udid), on: simulator, verb: "boot") {
            openSimulatorApp()
        }
    }

    /// Shuts down `simulator`, then reloads the list.
    func shutDown(_ simulator: Simulator) async {
        await perform(.shutdown(udid: simulator.udid), on: simulator, verb: "shut down")
    }

    /// Opens a deep link or universal link in a booted simulator.
    /// Returns true if simctl opened it.
    @discardableResult
    func openLink(_ text: String, on simulator: Simulator) async -> Bool {
        let verb = "open the link on"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        let url: URL
        do {
            url = try SimulatorLink.url(from: text)
        } catch {
            showActionError(error.localizedDescription)
            return false
        }
        // Opening a link does not change the list, so skip the reload.
        return await perform(.openURL(udid: simulator.udid, url: url), on: simulator, verb: verb, refreshAfter: false)
    }

    /// Sends the payload at `pushPayloadPath` to a booted simulator with
    /// `simctl push`, using `pushBundleID` or the payload's
    /// "Simulator Target Bundle". Returns true if simctl sent it.
    @discardableResult
    func sendPush(to simulator: Simulator) async -> Bool {
        let verb = "send the notification to"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        let notification: PushNotification
        do {
            notification = try PushPayload.notification(path: pushPayloadPath, bundleID: pushBundleID)
        } catch {
            showActionError(error.localizedDescription)
            return false
        }
        let command = SimctlCommand.push(
            udid: simulator.udid, bundleID: notification.bundleID, payload: notification.payloadURL)
        // A push does not change the list, so skip the reload.
        guard await perform(command, on: simulator, verb: verb, refreshAfter: false) else { return false }
        actionSuccessMessage = "Sent \(notification.payloadURL.lastPathComponent) to \(simulator.name)."
        return true
    }

    /// Sets a booted simulator's location to `locationLatitude` and
    /// `locationLongitude` with `simctl location set`. Returns true if simctl set it.
    @discardableResult
    func setLocation(on simulator: Simulator) async -> Bool {
        let verb = "set the location on"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        let coordinate: SimulatorCoordinate
        do {
            coordinate = try SimulatorLocation.coordinate(latitude: locationLatitude, longitude: locationLongitude)
        } catch {
            showActionError(error.localizedDescription)
            return false
        }
        let command = SimctlCommand.setLocation(
            udid: simulator.udid, latitude: coordinate.latitude, longitude: coordinate.longitude)
        // A location does not change the list, so skip the reload.
        guard await perform(command, on: simulator, verb: verb, refreshAfter: false) else { return false }
        actionSuccessMessage =
            "Set the location of \(simulator.name) to \(SimulatorLocation.format(coordinate.latitude)), "
            + "\(SimulatorLocation.format(coordinate.longitude))."
        return true
    }

    /// Clears a booted simulator's simulated location with `simctl location clear`.
    /// Returns true if simctl cleared it.
    @discardableResult
    func clearLocation(on simulator: Simulator) async -> Bool {
        let verb = "clear the location on"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        guard await perform(.clearLocation(udid: simulator.udid), on: simulator, verb: verb, refreshAfter: false)
        else { return false }
        actionSuccessMessage = "Cleared the location of \(simulator.name)."
        return true
    }

    /// Takes a screenshot of a booted simulator and puts it on the clipboard.
    /// simctl writes the PNG to a temporary file, which is deleted afterwards.
    /// Returns true if the image is on the clipboard.
    @discardableResult
    func copyScreenshot(of simulator: Simulator) async -> Bool {
        let verb = "copy a screenshot of"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        let file = files.temporaryFileURL()
        defer { files.removeItem(at: file) }
        // A screenshot does not change the list, so skip the reload.
        guard await perform(.screenshot(udid: simulator.udid, path: file), on: simulator, verb: verb, refreshAfter: false)
        else { return false }
        guard let image = files.loadImage(at: file) else {
            showActionError("Could not \(verb) \(simulator.name). simctl did not produce a readable image.")
            return false
        }
        guard pasteboard.copy(image) else {
            showActionError("Could not \(verb) \(simulator.name). The clipboard did not accept the image.")
            return false
        }
        actionSuccessMessage = "Copied a screenshot of \(simulator.name) to the clipboard."
        return true
    }

    /// Takes a screenshot of a booted simulator and saves it in
    /// `screenshotFolderPath` as `DeviceTray <date> at <time>.png`. An existing
    /// file is never overwritten. Returns true if simctl saved it.
    @discardableResult
    func saveScreenshot(of simulator: Simulator) async -> Bool {
        let verb = "save a screenshot of"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        let folder = URL(fileURLWithPath: screenshotFolderPath, isDirectory: true)
        guard files.isDirectory(folder) else {
            showActionError("Could not \(verb) \(simulator.name). The folder \(screenshotFolderPath) does not exist.")
            return false
        }
        let date = now()
        var number = 1
        var file = folder.appendingPathComponent(ScreenshotFileName.name(for: date, number: number))
        while files.fileExists(file) {
            number += 1
            file = folder.appendingPathComponent(ScreenshotFileName.name(for: date, number: number))
        }
        guard await perform(.screenshot(udid: simulator.udid, path: file), on: simulator, verb: verb, refreshAfter: false)
        else { return false }
        actionSuccessMessage = "Saved \(file.lastPathComponent) to \(folder.lastPathComponent)."
        return true
    }

    /// Overrides a booted simulator's status bar with `StatusBarOverride.clean`
    /// using `simctl status_bar override`. Returns true if simctl applied it.
    @discardableResult
    func applyCleanStatusBar(on simulator: Simulator) async -> Bool {
        let verb = "clean the status bar on"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        let command = SimctlCommand.overrideStatusBar(udid: simulator.udid, values: .clean)
        // The status bar does not change the list, so skip the reload.
        guard await perform(command, on: simulator, verb: verb, refreshAfter: false) else { return false }
        actionSuccessMessage = "Cleaned the status bar of \(simulator.name)."
        return true
    }

    /// Removes a booted simulator's status bar overrides with `simctl status_bar clear`.
    /// Returns true if simctl cleared them.
    @discardableResult
    func clearStatusBar(on simulator: Simulator) async -> Bool {
        let verb = "clear the status bar on"
        guard simulator.isBooted else {
            showActionError("Could not \(verb) \(simulator.name). Boot it first.")
            return false
        }
        guard await perform(.clearStatusBar(udid: simulator.udid), on: simulator, verb: verb, refreshAfter: false)
        else { return false }
        actionSuccessMessage = "Cleared the status bar of \(simulator.name)."
        return true
    }

    func dismissActionError() {
        actionErrorMessage = nil
    }

    func dismissActionSuccess() {
        actionSuccessMessage = nil
    }

    private func showActionError(_ message: String) {
        actionSuccessMessage = nil
        actionErrorMessage = message
    }

    /// Runs `command` unless `simulator` is already busy and sets
    /// `actionErrorMessage` on failure. With `refreshAfter`, reloads the list
    /// whether or not the command worked, because a failed command can still
    /// change a simulator's state. Returns true if the command succeeded.
    @discardableResult
    private func perform(
        _ command: SimctlCommand, on simulator: Simulator, verb: String, refreshAfter: Bool = true
    ) async -> Bool {
        guard !isBusy(simulator) else { return false }
        busySimulatorIDs.insert(simulator.id)
        actionErrorMessage = nil
        actionSuccessMessage = nil
        defer { busySimulatorIDs.remove(simulator.id) }

        var succeeded = true
        do {
            try await runner.perform(command)
        } catch {
            showActionError("Could not \(verb) \(simulator.name). \(error.localizedDescription)")
            succeeded = false
        }
        if refreshAfter {
            await refresh()
        }
        return succeeded
    }
}
