import AppKit
import XCTest
@testable import DeviceTray

final class ScreenshotFileNameTests: XCTestCase {
    private func date(_ hour: Int, _ minute: Int, _ second: Int, in zone: TimeZone) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = DateComponents(year: 2026, month: 12, day: 2, hour: hour, minute: minute, second: second)
        return try XCTUnwrap(calendar.date(from: components))
    }

    func testNameUsesDateAndTimeWithDots() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        XCTAssertEqual(
            ScreenshotFileName.name(for: try date(14, 5, 33, in: zone), timeZone: zone),
            "DeviceTray 2026-12-02 at 14.05.33.png")
    }

    func testNameUsesTwentyFourHourClockAndPadsDigits() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        XCTAssertEqual(
            ScreenshotFileName.name(for: try date(0, 1, 2, in: zone), timeZone: zone),
            "DeviceTray 2026-12-02 at 00.01.02.png")
    }

    func testNameFollowsTheTimeZone() throws {
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let lagos = try XCTUnwrap(TimeZone(identifier: "Africa/Lagos"))
        let instant = try date(14, 5, 33, in: utc)
        XCTAssertEqual(ScreenshotFileName.name(for: instant, timeZone: lagos), "DeviceTray 2026-12-02 at 15.05.33.png")
    }

    func testNumberAboveOneIsAddedBeforeExtension() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let instant = try date(14, 5, 33, in: zone)
        XCTAssertEqual(
            ScreenshotFileName.name(for: instant, timeZone: zone, number: 2),
            "DeviceTray 2026-12-02 at 14.05.33 2.png")
        XCTAssertEqual(
            ScreenshotFileName.name(for: instant, timeZone: zone, number: 1),
            "DeviceTray 2026-12-02 at 14.05.33.png")
    }
}

private actor ScreenshotRunner: SimctlRunning {
    private let performError: Error?
    private(set) var commands: [SimctlCommand] = []
    private(set) var listCalls = 0

    init(performError: Error? = nil) {
        self.performError = performError
    }

    func listDevicesJSON() async throws -> Data {
        listCalls += 1
        return Data()
    }

    func perform(_ command: SimctlCommand) async throws {
        commands.append(command)
        if let performError { throw performError }
    }
}

@MainActor
private final class FakeFileSystem: ScreenshotFileSystem {
    var defaultFolder = URL(fileURLWithPath: "/Users/me/Desktop", isDirectory: true)
    var directories: Set<String> = ["/Users/me/Desktop", "/Users/me/Shots"]
    var existingFiles: Set<String> = []
    var image: NSImage? = NSImage(size: NSSize(width: 4, height: 4))
    let temporaryFile = URL(fileURLWithPath: "/tmp/DeviceTray-fake.png")
    private(set) var loadedPaths: [String] = []
    private(set) var removedPaths: [String] = []

    func temporaryFileURL() -> URL { temporaryFile }
    func isDirectory(_ url: URL) -> Bool { directories.contains(url.path) }
    func fileExists(_ url: URL) -> Bool { existingFiles.contains(url.path) }

    func loadImage(at url: URL) -> NSImage? {
        loadedPaths.append(url.path)
        return image
    }

    func removeItem(at url: URL) {
        removedPaths.append(url.path)
    }
}

@MainActor
private final class FakePasteboard: ImagePasteboard {
    var accepts = true
    private(set) var copied: [NSImage] = []

    func copy(_ image: NSImage) -> Bool {
        guard accepts else { return false }
        copied.append(image)
        return true
    }
}

@MainActor
final class SimulatorScreenshotActionTests: XCTestCase {
    private let shutDownPhone = Simulator(
        name: "iPhone 15 Pro", udid: "B3E8F1A4-62C7-4D09-9A5B-0C1D2E3F4A51", state: "Shutdown", isAvailable: true)
    private let bootedPad = Simulator(
        name: "iPad Pro 11-inch", udid: "C94D2B67-1E3A-45F8-B7C0-8A9D6E5F4B32", state: "Booted", isAvailable: true)

    private let suiteName = "SimulatorScreenshotActionTests-\(UUID().uuidString)"
    private lazy var defaults = UserDefaults(suiteName: suiteName)!
    private let files = FakeFileSystem()
    private let pasteboard = FakePasteboard()

    private lazy var clock: Date = {
        var components = DateComponents(year: 2026, month: 12, day: 2, hour: 14, minute: 5, second: 33)
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = .current
        return components.date!
    }()

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeModel(_ runner: ScreenshotRunner) -> SimulatorListViewModel {
        let instant = clock
        return SimulatorListViewModel(
            runner: runner, openSimulatorApp: {}, defaults: defaults,
            pasteboard: pasteboard, files: files, now: { instant })
    }

    // MARK: Copy

    func testCopyTakesScreenshotToTempFilePutsImageOnClipboardAndDeletesFile() async {
        let runner = ScreenshotRunner()
        let model = makeModel(runner)

        let copied = await model.copyScreenshot(of: bootedPad)

        XCTAssertTrue(copied)
        let commands = await runner.commands
        let listCalls = await runner.listCalls
        XCTAssertEqual(commands, [.screenshot(udid: bootedPad.udid, path: files.temporaryFile)])
        XCTAssertEqual(listCalls, 0)
        XCTAssertEqual(files.loadedPaths, [files.temporaryFile.path])
        XCTAssertEqual(pasteboard.copied.count, 1)
        XCTAssertEqual(files.removedPaths, [files.temporaryFile.path])
        XCTAssertNil(model.actionErrorMessage)
        XCTAssertEqual(model.actionSuccessMessage, "Copied a screenshot of iPad Pro 11-inch to the clipboard.")
        XCTAssertFalse(model.isBusy(bootedPad))
    }

    func testCopyOnShutDownSimulatorIsRejected() async {
        let runner = ScreenshotRunner()
        let model = makeModel(runner)

        let copied = await model.copyScreenshot(of: shutDownPhone)

        XCTAssertFalse(copied)
        let commands = await runner.commands
        XCTAssertTrue(commands.isEmpty)
        XCTAssertTrue(pasteboard.copied.isEmpty)
        XCTAssertEqual(model.actionErrorMessage, "Could not copy a screenshot of iPhone 15 Pro. Boot it first.")
    }

    func testCopyFailureFromSimctlShowsErrorAndLeavesClipboardAlone() async throws {
        let failure = SimctlError.failed(status: 60, message: "Unable to capture screenshot")
        let model = makeModel(ScreenshotRunner(performError: failure))

        let copied = await model.copyScreenshot(of: bootedPad)

        XCTAssertFalse(copied)
        let message = try XCTUnwrap(model.actionErrorMessage)
        XCTAssertTrue(message.hasPrefix("Could not copy a screenshot of iPad Pro 11-inch."))
        XCTAssertTrue(message.contains("exit code 60"))
        XCTAssertTrue(pasteboard.copied.isEmpty)
        XCTAssertNil(model.actionSuccessMessage)
        // A half-written temporary file must not stay behind.
        XCTAssertEqual(files.removedPaths, [files.temporaryFile.path])
    }

    func testCopyWithUnreadableImageShowsErrorAndDeletesFile() async {
        files.image = nil
        let model = makeModel(ScreenshotRunner())

        let copied = await model.copyScreenshot(of: bootedPad)

        XCTAssertFalse(copied)
        XCTAssertEqual(
            model.actionErrorMessage,
            "Could not copy a screenshot of iPad Pro 11-inch. simctl did not produce a readable image.")
        XCTAssertTrue(pasteboard.copied.isEmpty)
        XCTAssertEqual(files.removedPaths, [files.temporaryFile.path])
    }

    func testCopyWhenClipboardRefusesShowsErrorAndDeletesFile() async {
        pasteboard.accepts = false
        let model = makeModel(ScreenshotRunner())

        let copied = await model.copyScreenshot(of: bootedPad)

        XCTAssertFalse(copied)
        XCTAssertEqual(
            model.actionErrorMessage,
            "Could not copy a screenshot of iPad Pro 11-inch. The clipboard did not accept the image.")
        XCTAssertNil(model.actionSuccessMessage)
        XCTAssertEqual(files.removedPaths, [files.temporaryFile.path])
    }

    // MARK: Save

    func testSaveWritesNamedFileToDesktopByDefault() async {
        let runner = ScreenshotRunner()
        let model = makeModel(runner)
        XCTAssertEqual(model.screenshotFolderPath, "/Users/me/Desktop")

        let saved = await model.saveScreenshot(of: bootedPad)

        XCTAssertTrue(saved)
        let commands = await runner.commands
        let listCalls = await runner.listCalls
        let expectedName = ScreenshotFileName.name(for: clock)
        XCTAssertEqual(
            commands, [.screenshot(udid: bootedPad.udid, path: URL(fileURLWithPath: "/Users/me/Desktop/\(expectedName)"))])
        XCTAssertEqual(listCalls, 0)
        XCTAssertNil(model.actionErrorMessage)
        XCTAssertEqual(model.actionSuccessMessage, "Saved \(expectedName) to Desktop.")
        XCTAssertTrue(pasteboard.copied.isEmpty)
        XCTAssertFalse(model.isBusy(bootedPad))
    }

    func testSaveUsesTheChosenFolder() async {
        let runner = ScreenshotRunner()
        let model = makeModel(runner)
        model.screenshotFolderPath = "/Users/me/Shots"

        await model.saveScreenshot(of: bootedPad)

        let commands = await runner.commands
        let expectedName = ScreenshotFileName.name(for: clock)
        XCTAssertEqual(
            commands, [.screenshot(udid: bootedPad.udid, path: URL(fileURLWithPath: "/Users/me/Shots/\(expectedName)"))])
        XCTAssertEqual(model.actionSuccessMessage, "Saved \(expectedName) to Shots.")
    }

    func testSaveDoesNotOverwriteAnExistingFile() async {
        let runner = ScreenshotRunner()
        let model = makeModel(runner)
        files.existingFiles = [
            "/Users/me/Desktop/\(ScreenshotFileName.name(for: clock))",
            "/Users/me/Desktop/\(ScreenshotFileName.name(for: clock, number: 2))",
        ]

        await model.saveScreenshot(of: bootedPad)

        let commands = await runner.commands
        let expectedName = ScreenshotFileName.name(for: clock, number: 3)
        XCTAssertEqual(
            commands, [.screenshot(udid: bootedPad.udid, path: URL(fileURLWithPath: "/Users/me/Desktop/\(expectedName)"))])
    }

    func testSaveOnShutDownSimulatorIsRejected() async {
        let runner = ScreenshotRunner()
        let model = makeModel(runner)

        let saved = await model.saveScreenshot(of: shutDownPhone)

        XCTAssertFalse(saved)
        let commands = await runner.commands
        XCTAssertTrue(commands.isEmpty)
        XCTAssertEqual(model.actionErrorMessage, "Could not save a screenshot of iPhone 15 Pro. Boot it first.")
    }

    func testSaveToMissingFolderShowsErrorAndRunsNothing() async {
        let runner = ScreenshotRunner()
        let model = makeModel(runner)
        model.screenshotFolderPath = "/Users/me/Gone"

        let saved = await model.saveScreenshot(of: bootedPad)

        XCTAssertFalse(saved)
        let commands = await runner.commands
        XCTAssertTrue(commands.isEmpty)
        XCTAssertEqual(
            model.actionErrorMessage,
            "Could not save a screenshot of iPad Pro 11-inch. The folder /Users/me/Gone does not exist.")
    }

    func testSaveFailureFromSimctlShowsErrorAndNoSuccess() async throws {
        let failure = SimctlError.failed(status: 60, message: "Unable to capture screenshot")
        let model = makeModel(ScreenshotRunner(performError: failure))

        let saved = await model.saveScreenshot(of: bootedPad)

        XCTAssertFalse(saved)
        let message = try XCTUnwrap(model.actionErrorMessage)
        XCTAssertTrue(message.hasPrefix("Could not save a screenshot of iPad Pro 11-inch."))
        XCTAssertTrue(message.contains("exit code 60"))
        XCTAssertNil(model.actionSuccessMessage)
    }

    func testErrorReplacesEarlierSuccessMessage() async {
        let model = makeModel(ScreenshotRunner())
        await model.copyScreenshot(of: bootedPad)
        XCTAssertNotNil(model.actionSuccessMessage)

        await model.saveScreenshot(of: shutDownPhone)

        XCTAssertNil(model.actionSuccessMessage)
        XCTAssertNotNil(model.actionErrorMessage)
    }

    // MARK: Remembered folder

    func testRemembersTheChosenFolder() {
        let first = makeModel(ScreenshotRunner())
        XCTAssertEqual(first.screenshotFolderPath, "/Users/me/Desktop")

        first.screenshotFolderPath = "/Users/me/Shots"

        let second = makeModel(ScreenshotRunner())
        XCTAssertEqual(second.screenshotFolderPath, "/Users/me/Shots")
    }
}
