import Foundation

/// The values passed to `simctl status_bar <udid> override`.
/// The flag names and allowed values come from `xcrun simctl status_bar --help`.
struct StatusBarOverride: Equatable, Sendable {
    var time: String
    /// One of "charging", "charged" or "discharging".
    var batteryState: String
    /// 0 to 100.
    var batteryLevel: Int
    /// One of "notSupported", "searching", "failed" or "active".
    var cellularMode: String
    /// 0 to 4.
    var cellularBars: Int
    /// 0 to 3.
    var wifiBars: Int
    /// One of "hide", "wifi", "3g", "4g", "lte", "lte-a", "lte+", "5g", "5g+", "5g-uwb" or "5g-uc".
    var dataNetwork: String

    /// A clean screenshot look: 9:41, a full battery, full cellular and Wi-Fi bars.
    static let clean = StatusBarOverride(
        time: "9:41",
        batteryState: "charged",
        batteryLevel: 100,
        cellularMode: "active",
        cellularBars: 4,
        wifiBars: 3,
        dataNetwork: "wifi")

    /// The flags that follow `override` on the simctl command line.
    var arguments: [String] {
        [
            "--time", time,
            "--batteryState", batteryState,
            "--batteryLevel", String(batteryLevel),
            "--cellularMode", cellularMode,
            "--cellularBars", String(cellularBars),
            "--wifiBars", String(wifiBars),
            "--dataNetwork", dataNetwork,
        ]
    }
}
