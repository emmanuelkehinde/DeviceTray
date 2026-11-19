import XCTest
@testable import DeviceTray

final class SimulatorLocationTests: XCTestCase {
    func testParsesValidCoordinate() throws {
        let coordinate = try SimulatorLocation.coordinate(latitude: " 37.7749 ", longitude: "-122.4194\n")
        XCTAssertEqual(coordinate, SimulatorCoordinate(latitude: 37.7749, longitude: -122.4194))
    }

    func testAcceptsBoundaryValues() throws {
        XCTAssertEqual(
            try SimulatorLocation.coordinate(latitude: "-90", longitude: "180"),
            SimulatorCoordinate(latitude: -90, longitude: 180))
        XCTAssertEqual(
            try SimulatorLocation.coordinate(latitude: "90", longitude: "-180"),
            SimulatorCoordinate(latitude: 90, longitude: -180))
    }

    func testRejectsEmptyValues() {
        assertThrows(latitude: "", longitude: "10", .emptyLatitude)
        assertThrows(latitude: "  ", longitude: "10", .emptyLatitude)
        assertThrows(latitude: "10", longitude: "", .emptyLongitude)
    }

    func testRejectsNonNumbers() {
        assertThrows(latitude: "north", longitude: "10", .invalidLatitude)
        assertThrows(latitude: "nan", longitude: "10", .invalidLatitude)
        assertThrows(latitude: "inf", longitude: "10", .invalidLatitude)
        assertThrows(latitude: "1e1", longitude: "10", .invalidLatitude)
        assertThrows(latitude: "37,7749", longitude: "10", .invalidLatitude)
        assertThrows(latitude: "10", longitude: "12.3.4", .invalidLongitude)
        assertThrows(latitude: "10", longitude: "10 20", .invalidLongitude)
    }

    func testRejectsOutOfRangeValues() {
        assertThrows(latitude: "90.0001", longitude: "0", .latitudeOutOfRange)
        assertThrows(latitude: "-91", longitude: "0", .latitudeOutOfRange)
        assertThrows(latitude: "0", longitude: "180.5", .longitudeOutOfRange)
        assertThrows(latitude: "0", longitude: "-181", .longitudeOutOfRange)
    }

    func testFormatDropsTrailingZerosAndExponents() {
        XCTAssertEqual(SimulatorLocation.format(37.7749), "37.7749")
        XCTAssertEqual(SimulatorLocation.format(10), "10")
        XCTAssertEqual(SimulatorLocation.format(-0.00001), "-0.00001")
        XCTAssertEqual(SimulatorLocation.format(-0.0), "0")
    }

    private func assertThrows(
        latitude: String, longitude: String, _ expected: SimulatorLocationError,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertThrowsError(try SimulatorLocation.coordinate(latitude: latitude, longitude: longitude), file: file, line: line) {
            XCTAssertEqual($0 as? SimulatorLocationError, expected, file: file, line: line)
        }
    }
}
