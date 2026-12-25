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
