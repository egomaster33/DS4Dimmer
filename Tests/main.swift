import Foundation

func check(_ ok: Bool, _ what: String) {
    print(ok ? "ok    \(what)" : "FAIL  \(what)")
    if !ok { exit(1) }
}

let blue = RGB(r: 0, g: 0, b: 255)
check(LightReport.crc32(Array("123456789".utf8)) == 0xCBF4_3926, "CRC-32 standard check value")
check(blue.dimmed(to: 1) == blue, "full brightness leaves the colour unchanged")
check(blue.dimmed(to: 0) == RGB(r: 0, g: 0, b: 0), "zero turns the light off")
check(blue.dimmed(to: 0.001) == RGB(r: 0, g: 0, b: 1), "lowest setting stays lit")
check(blue.dimmed(to: 0.5) == RGB(r: 0, g: 0, b: 64), "half brightness is squared")

let c = RGB(r: 1, g: 2, b: 3)
let usb = LightReport.usb(c), bt = LightReport.bluetooth(c)
check(usb.count == 32 && usb[0] == 0x05 && Array(usb[6...8]) == [1, 2, 3], "USB layout")
check(bt.count == 78 && bt[0] == 0x11 && Array(bt[8...10]) == [1, 2, 3], "Bluetooth layout")
check(usb[1] & 1 == 0 && bt[3] & 1 == 0, "rumble is not touched")
// CRC-32 over data followed by its own little-endian CRC always gives this residue.
check(LightReport.crc32([0xA2] + bt) == 0x2144_DF1C, "Bluetooth CRC is valid")

// Any colour from the wheel must stay readable as a menu bar icon.
var worstOnDark = 1.0, worstOnLight = 0.0
for r in stride(from: 0, through: 255, by: 51) {
    for g in stride(from: 0, through: 255, by: 51) {
        for b in stride(from: 0, through: 255, by: 51) {
            let c = RGB(r: UInt8(r), g: UInt8(g), b: UInt8(b))
            worstOnDark = min(worstOnDark, c.legible(onDark: true).luminance)
            worstOnLight = max(worstOnLight, c.legible(onDark: false).luminance)
        }
    }
}
check(worstOnDark >= 0.2 && worstOnLight <= 0.3, "icon colours stand out on dark and light menu bars")
check(RGB(r: 255, g: 0, b: 0).legible(onDark: true) == RGB(r: 255, g: 0, b: 0), "readable colours are left unchanged")

check(RGB(hue: 0) == RGB(r: 255, g: 0, b: 0) && RGB(hue: 1.0 / 3) == RGB(r: 0, g: 255, b: 0)
    && RGB(hue: 2.0 / 3) == blue && RGB(hue: 0.5) == RGB(r: 0, g: 255, b: 255), "hues map to the right colours")
let fade = Fade(from: RGB(r: 255, g: 0, b: 0), to: blue)
check(fade.color(after: 0) == fade.from && fade.color(after: Fade.duration) == blue
    && fade.color(after: 99) == blue, "fade starts and ends on the right colours")
check(fade.color(after: Fade.duration / 2) == RGB(r: 128, g: 0, b: 128), "fade passes through the midpoint")

func battery(_ id: UInt8, count: Int, status: UInt8, at offset: Int, next: UInt8 = 0, adaptor: Bool = false) -> Battery? {
    var report = [UInt8](repeating: 0, count: count)
    report[0] = id
    if offset + 1 < count { report[offset] = status; report[offset + 1] = next }
    return report.withUnsafeBufferPointer { Battery(report: $0, adaptor: adaptor) }
}
check(battery(0x11, count: 78, status: 0x08, at: 32) == Battery(percent: 85, pluggedIn: false), "Bluetooth battery level")
check(battery(0x01, count: 64, status: 0x1B, at: 30) == Battery(percent: 100, pluggedIn: true), "USB battery level")
check(battery(0x01, count: 10, status: 0, at: 30) == nil, "short reports have no battery level")
check(battery(0x01, count: 64, status: 0, at: 30, next: 0x04, adaptor: true) == nil, "empty wireless adaptor is ignored")
check(Battery(percent: 15, pluggedIn: false).isLow(below: 20) && !Battery(percent: 25, pluggedIn: false).isLow(below: 20)
    && Battery(percent: 85, pluggedIn: false).isLow(below: 90), "warning starts below the chosen level")
check(!Battery(percent: 5, pluggedIn: true).isLow(below: 90), "no warning while plugged in")
check(Battery.threshold(.nan) == 20 && Battery.threshold(-1e300) == 10 && Battery.threshold(1e300) == 90
    && Battery.threshold(34) == 30, "any stored trigger level is made valid")

/// Plays `seconds` of a 120 beats-per-minute kick drum over a quiet hum, and returns the pulse every 10 ms.
func play(volume: Double, seconds: Double = 6, beats: Bool = true) -> (pulses: [Double], meter: MusicMeter) {
    var meter = MusicMeter(), pulses: [Double] = []
    let rate = 48000.0
    for block in 0..<Int(seconds * 100) {
        let samples = (0..<480).map { i -> Float in
            let t = Double(block * 480 + i) / rate, sinceBeat = t.truncatingRemainder(dividingBy: 0.5)
            let kick = beats ? exp(-sinceBeat * 18) * sin(2 * .pi * 60 * t) : 0
            return Float(volume * (kick + 0.1 * sin(2 * .pi * 440 * t)))
        }
        meter.add(samples, sampleRate: rate)
        pulses.append(meter.pulse)
    }
    return (pulses, meter)
}
for volume in [0.5, 0.02] {
    let pulses = play(volume: volume).pulses.suffix(200) // the last 2 seconds: 4 beats
    let rises = zip(pulses, pulses.dropFirst()).filter { $0 < 0.5 && $1 >= 0.5 }.count
    check((3...4).contains(rises) && pulses.max()! > 0.8 && pulses.min()! < 0.25, "pulses once per beat at volume \(volume)")
}
var quiet = play(volume: 0.5, seconds: 2).meter
check(quiet.silence == 0, "music is heard")
for _ in 0..<300 { quiet.add([Float](repeating: 0, count: 480), sampleRate: 48000) }
check(quiet.silence > 2.9 && quiet.pulse < 0.01, "silence is noticed")
quiet.add([.nan, .infinity], sampleRate: 48000)
check(quiet.pulse.isFinite, "bad samples are ignored")
