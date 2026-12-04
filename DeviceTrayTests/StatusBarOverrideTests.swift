import XCTest
@testable import DeviceTray

final class StatusBarOverrideTests: XCTestCase {
    func testCleanDefaults() {
        let clean = StatusBarOverride.clean
        XCTAssertEqual(clean.time, "9:41")
        XCTAssertEqual(clean.batteryState, "charged")
        XCTAssertEqual(clean.batteryLevel, 100)
        XCTAssertEqual(clean.cellularMode, "active")
        XCTAssertEqual(clean.cellularBars, 4)
        XCTAssertEqual(clean.wifiBars, 3)
        XCTAssertEqual(clean.dataNetwork, "wifi")
    }

    func testCleanArgumentsAreFlagValuePairs() {
        XCTAssertEqual(
            StatusBarOverride.clean.arguments,
            [
                "--time", "9:41",
                "--batteryState", "charged",
                "--batteryLevel", "100",
                "--cellularMode", "active",
                "--cellularBars", "4",
                "--wifiBars", "3",
                "--dataNetwork", "wifi",
            ])
    }

    func testCleanValuesStayInSimctlRanges() {
        let clean = StatusBarOverride.clean
        XCTAssertTrue((0...100).contains(clean.batteryLevel))
        XCTAssertTrue((0...4).contains(clean.cellularBars))
        XCTAssertTrue((0...3).contains(clean.wifiBars))
        XCTAssertTrue(["charging", "charged", "discharging"].contains(clean.batteryState))
        XCTAssertTrue(["notSupported", "searching", "failed", "active"].contains(clean.cellularMode))
    }
}
