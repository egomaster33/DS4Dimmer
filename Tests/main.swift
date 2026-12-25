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
