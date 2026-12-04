import XCTest
@testable import DeviceTray

final class SimctlCommandTests: XCTestCase {
    private let udid = "B3E8F1A4-62C7-4D09-9A5B-0C1D2E3F4A51"

    func testBootArguments() {
        XCTAssertEqual(SimctlCommand.boot(udid: udid).arguments, ["simctl", "boot", udid])
    }

    func testShutdownArguments() {
        XCTAssertEqual(SimctlCommand.shutdown(udid: udid).arguments, ["simctl", "shutdown", udid])
    }

    func testOpenURLArguments() throws {
        let url = try XCTUnwrap(URL(string: "myapp://orders/42?tab=details"))
        XCTAssertEqual(
            SimctlCommand.openURL(udid: udid, url: url).arguments,
            ["simctl", "openurl", udid, "myapp://orders/42?tab=details"])
    }

    func testPushArgumentsWithBundleID() {
        let payload = URL(fileURLWithPath: "/Users/me/Payloads/order shipped.json")
        XCTAssertEqual(
            SimctlCommand.push(udid: udid, bundleID: "com.example.app", payload: payload).arguments,
            ["simctl", "push", udid, "com.example.app", "/Users/me/Payloads/order shipped.json"])
    }

    func testPushArgumentsWithoutBundleIDLeaveItOut() {
        let payload = URL(fileURLWithPath: "/tmp/push.json")
        XCTAssertEqual(
            SimctlCommand.push(udid: udid, bundleID: nil, payload: payload).arguments,
            ["simctl", "push", udid, "/tmp/push.json"])
    }

    func testSetLocationArguments() {
        XCTAssertEqual(
            SimctlCommand.setLocation(udid: udid, latitude: 37.7749, longitude: -122.4194).arguments,
            ["simctl", "location", udid, "set", "37.7749,-122.4194"])
    }

    func testSetLocationArgumentsAvoidExponentForms() {
        XCTAssertEqual(
            SimctlCommand.setLocation(udid: udid, latitude: 0.00001, longitude: 180).arguments,
            ["simctl", "location", udid, "set", "0.00001,180"])
    }

    func testClearLocationArguments() {
        XCTAssertEqual(SimctlCommand.clearLocation(udid: udid).arguments, ["simctl", "location", udid, "clear"])
    }

    func testScreenshotArguments() {
        let path = URL(fileURLWithPath: "/Users/me/Desktop/DeviceTray 2026-12-02 at 14.05.33.png")
        XCTAssertEqual(
            SimctlCommand.screenshot(udid: udid, path: path).arguments,
            ["simctl", "io", udid, "screenshot", "--type=png", "/Users/me/Desktop/DeviceTray 2026-12-02 at 14.05.33.png"])
    }

    func testOverrideStatusBarArguments() {
        XCTAssertEqual(
            SimctlCommand.overrideStatusBar(udid: udid, values: .clean).arguments,
            [
                "simctl", "status_bar", udid, "override",
                "--time", "9:41",
                "--batteryState", "charged",
                "--batteryLevel", "100",
                "--cellularMode", "active",
                "--cellularBars", "4",
                "--wifiBars", "3",
                "--dataNetwork", "wifi",
            ])
    }

    func testOverrideStatusBarArgumentsUseCustomValues() {
        let values = StatusBarOverride(
            time: "12:00", batteryState: "discharging", batteryLevel: 20, cellularMode: "searching",
            cellularBars: 1, wifiBars: 0, dataNetwork: "5g")
        XCTAssertEqual(
            SimctlCommand.overrideStatusBar(udid: udid, values: values).arguments,
            [
                "simctl", "status_bar", udid, "override",
                "--time", "12:00",
                "--batteryState", "discharging",
                "--batteryLevel", "20",
                "--cellularMode", "searching",
                "--cellularBars", "1",
                "--wifiBars", "0",
                "--dataNetwork", "5g",
            ])
    }

    func testClearStatusBarArguments() {
        XCTAssertEqual(SimctlCommand.clearStatusBar(udid: udid).arguments, ["simctl", "status_bar", udid, "clear"])
    }
}
