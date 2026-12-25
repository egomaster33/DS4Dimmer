import Foundation

struct RGB: Equatable {
    var r: UInt8, g: UInt8, b: UInt8

    /// The controller has no brightness control: dimming means sending smaller RGB values.
    /// `level` is the 0...1 slider position. It is squared because the eye is far more
    /// sensitive at the dark end, which is where fine control matters.
    func dimmed(to level: Double) -> RGB {
        let level = min(max(level, 0), 1)
        guard level > 0 else { return RGB(r: 0, g: 0, b: 0) }
        func scale(_ v: UInt8) -> UInt8 {
            // Keep lit channels at 1 or more so the lowest settings never go dark by rounding.
            v == 0 ? 0 : UInt8(max(1, (Double(v) * level * level).rounded()))
        }
        return RGB(r: scale(r), g: scale(g), b: scale(b))
    }

    /// WCAG relative luminance, 0 (black) to 1 (white).
    var luminance: Double {
        func linear(_ v: UInt8) -> Double {
            let s = Double(v) / 255
            return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// The same hue, lightened or darkened just enough to stand out on a dark or light menu bar.
    func legible(onDark: Bool) -> RGB {
        let target: Double = onDark ? 255 : 0
        for step in 0...20 {
            func mix(_ v: UInt8) -> UInt8 {
                UInt8((Double(v) + (target - Double(v)) * Double(step) / 20).rounded())
            }
            let c = RGB(r: mix(r), g: mix(g), b: mix(b))
            if onDark ? c.luminance >= 0.2 : c.luminance <= 0.3 { return c }
        }
        return self
    }
}

/// Builds the DualShock 4 output reports that carry the light bar colour.
enum LightReport {
    /// 0x02 = apply light bar colour, 0x04 = apply flash timing (left at zero, so steady).
    /// 0x01 (rumble) is deliberately left out so a game's vibration isn't cancelled.
    private static let features: UInt8 = 0x06

    /// USB: report 0x05, 32 bytes, colour at bytes 6-8.
    static func usb(_ c: RGB) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: 32)
        report[0] = 0x05
        report[1] = features
        report[2] = 0x04
        report[6] = c.r
        report[7] = c.g
        report[8] = c.b
        return report
    }

    /// Bluetooth: report 0x11, 78 bytes, colour at bytes 8-10, CRC-32 in the last four.
    /// The controller ignores the report if the CRC is wrong.
    static func bluetooth(_ c: RGB) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: 78)
        report[0] = 0x11
        report[1] = 0xC0 // HID data + CRC present
        report[3] = features
        report[4] = 0x04
        report[8] = c.r
        report[9] = c.g
        report[10] = c.b
        // The CRC also covers the Bluetooth HID header byte (0xA2), which isn't in the buffer.
        let crc = crc32([0xA2] + report[0..<74])
        for i in 0..<4 { report[74 + i] = UInt8(truncatingIfNeeded: crc >> UInt32(8 * i)) }
        return report
    }

    static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        return ~crc
    }
}
