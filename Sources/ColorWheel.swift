import AppKit

extension RGB {
    /// For saving in preferences as 0xRRGGBB. Extra bits from a corrupt value are ignored.
    var hex: Int { Int(r) << 16 | Int(g) << 8 | Int(b) }

    init(hex: Int) {
        self.init(r: UInt8(hex >> 16 & 255), g: UInt8(hex >> 8 & 255), b: UInt8(hex & 255))
    }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    init?(_ color: NSColor) {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
        self.init(r: byte(c.redComponent), g: byte(c.greenComponent), b: byte(c.blueComponent))
    }
}

/// Shows the macOS colour panel, which has a colour wheel and RGB sliders.
final class ColorWheel: NSObject {
    var onPick: ((RGB) -> Void)?

    func show(_ color: RGB) {
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.showsAlpha = false
        panel.mode = .wheel
        panel.color = color.nsColor
        panel.isContinuous = true
        panel.hidesOnDeactivate = false
        panel.setTarget(self)
        panel.setAction(#selector(picked(_:)))
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc func picked(_ panel: NSColorPanel) {
        if let rgb = RGB(panel.color) { onPick?(rgb) }
    }
}
