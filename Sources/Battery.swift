import Foundation

struct Battery: Equatable {
    /// The controller only reports tenths, so this is the middle of the step: 5, 15, 25 ... 95, or 100.
    let percent: Int
    let pluggedIn: Bool

    /// Plugged-in controllers are already charging, so they don't need a warning.
    func isLow(below threshold: Int) -> Bool { percent < threshold && !pluggedIn }

    /// Turns any stored or slider value into a usable warning threshold: 10, 20 ... 90.
    /// Finer steps would make no difference, because the controller reports in tenths.
    static func threshold(_ value: Double) -> Int {
        guard value.isFinite else { return 20 }
        return Int((min(max(value, 10), 90) / 10).rounded()) * 10
    }

    /// The SF Symbol that shows this level.
    var symbol: String {
        if pluggedIn { return "battery.100.bolt" }
        return switch percent {
        case ..<10: "battery.0"
        case ..<40: "battery.25"
        case ..<65: "battery.50"
        case ..<90: "battery.75"
        default: "battery.100"
        }
    }

    init(percent: Int, pluggedIn: Bool) {
        self.percent = percent
        self.pluggedIn = pluggedIn
    }

    /// Reads the battery from a full DualShock 4 input report, or returns nil if it has none.
    /// The same report carries the buttons and sticks, which are ignored.
    init?(report: UnsafeBufferPointer<UInt8>, adaptor: Bool) {
        guard let id = report.first else { return nil }
        let offset: Int
        switch id {
        case 0x01 where report.count >= 64: offset = 30 // USB
        case 0x11 where report.count >= 78: offset = 32 // Bluetooth
        default: return nil // The short Bluetooth report has no battery level
        }
        // The wireless adaptor keeps sending empty reports while no controller is paired to it.
        if adaptor, report[offset + 1] & 0x04 != 0 { return nil }
        let step = Int(report[offset] & 0x0F)
        self.init(percent: step >= 10 ? 100 : step * 10 + 5, pluggedIn: report[offset] & 0x10 != 0)
    }
}
