import Foundation

enum SimulatorLocationError: LocalizedError, Equatable {
    case emptyLatitude
    case emptyLongitude
    case invalidLatitude
    case invalidLongitude
    case latitudeOutOfRange
    case longitudeOutOfRange

    var errorDescription: String? {
        switch self {
        case .emptyLatitude:
            return "Enter a latitude."
        case .emptyLongitude:
            return "Enter a longitude."
        case .invalidLatitude:
            return "The latitude must be a number, such as 37.7749."
        case .invalidLongitude:
            return "The longitude must be a number, such as -122.4194."
        case .latitudeOutOfRange:
            return "The latitude must be between -90 and 90."
        case .longitudeOutOfRange:
            return "The longitude must be between -180 and 180."
        }
    }
}

/// A checked latitude and longitude in degrees.
struct SimulatorCoordinate: Equatable, Sendable {
    let latitude: Double
    let longitude: Double
}

/// Checks text typed as a latitude and longitude before it goes to
/// `simctl location set`.
enum SimulatorLocation {
    /// Parses both values after trimming whitespace. Latitude must be from
    /// -90 to 90 and longitude from -180 to 180. Both must be plain decimal
    /// numbers, so "nan", "inf" and exponent forms are rejected.
    static func coordinate(latitude: String, longitude: String) throws -> SimulatorCoordinate {
        let latitudeText = latitude.trimmingCharacters(in: .whitespacesAndNewlines)
        let longitudeText = longitude.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !latitudeText.isEmpty else { throw SimulatorLocationError.emptyLatitude }
        guard !longitudeText.isEmpty else { throw SimulatorLocationError.emptyLongitude }
        guard let latitudeValue = decimal(latitudeText) else { throw SimulatorLocationError.invalidLatitude }
        guard let longitudeValue = decimal(longitudeText) else { throw SimulatorLocationError.invalidLongitude }
        guard (-90...90).contains(latitudeValue) else { throw SimulatorLocationError.latitudeOutOfRange }
        guard (-180...180).contains(longitudeValue) else { throw SimulatorLocationError.longitudeOutOfRange }
        return SimulatorCoordinate(latitude: latitudeValue, longitude: longitudeValue)
    }

    /// Formats a degree value for simctl: up to six decimal places, no
    /// exponent and no trailing zeros.
    static func format(_ value: Double) -> String {
        var text = String(format: "%.6f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text == "-0" ? "0" : text
    }

    private static func decimal(_ text: String) -> Double? {
        let allowed = Set("0123456789.-+")
        guard text.allSatisfy(allowed.contains) else { return nil }
        guard let value = Double(text), value.isFinite else { return nil }
        return value
    }
}
