import AppKit

enum MenuBarIconStyle: String, CaseIterable, Identifiable {
    case lightBar = "Light bar color"
    case automatic = "Automatic"
    case black = "Black"
    case white = "White"

    var id: String { rawValue }
}

enum MenuBarIcon {
    private static var symbol: NSImage {
        NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: "DS4 Dimmer")!
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))!
    }

    /// One half of the low-battery flash, whatever icon style is chosen: red, then faint red.
    static func warning(lit: Bool) -> NSImage {
        let symbol = symbol
        let image = NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect)
            NSColor(srgbRed: 1, green: 0, blue: 0, alpha: lit ? 1 : 0.2).set()
            rect.fill(using: .sourceIn)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "DS4 Dimmer, controller battery low"
        return image
    }

    /// `color` is the light bar colour, or nil while the light is off or not being controlled.
    static func image(style: MenuBarIconStyle, color: RGB?) -> NSImage {
        let symbol = symbol
        let fixed: NSColor? = switch style {
        case .black: .black
        case .white: .white
        case .lightBar, .automatic: nil
        }
        if fixed == nil, style == .automatic || color == nil {
            symbol.isTemplate = true // macOS picks black or white to suit the menu bar
            return symbol
        }

        // macOS redraws this for each menu bar, with that bar's own light or dark appearance.
        // That can differ from the system setting, because it also depends on the wallpaper.
        let image = NSImage(size: symbol.size, flipped: false) { rect in
            let dark = NSAppearance.currentDrawing().bestMatch(
                from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { $0 == .darkAqua || $0 == .vibrantDark }
            symbol.draw(in: rect)
            (fixed ?? color!.legible(onDark: dark ?? false).nsColor).set()
            rect.fill(using: .sourceIn)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "DS4 Dimmer"
        return image
    }
}
