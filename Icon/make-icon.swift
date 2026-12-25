// Draws the app icon. To rebuild it after a change, from the project folder:
//   swift Icon/make-icon.swift build/AppIcon.iconset
//   iconutil -c icns build/AppIcon.iconset -o Icon/AppIcon.icns
import AppKit

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func gradient(_ a: CGColor, _ b: CGColor) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [a, b] as CFArray, locations: nil)!
}

/// All coordinates are on a 1024 x 1024 canvas with the origin at the bottom left.
func draw(_ c: CGContext) {
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.addPath(tile)
    c.clip()
    c.drawLinearGradient(gradient(rgb(0x26345C), rgb(0x0B1022)), start: CGPoint(x: 512, y: 924),
                         end: CGPoint(x: 512, y: 100), options: [])

    // Glow behind the light bar
    c.drawRadialGradient(gradient(rgb(0x2F7BFF, 0.75), rgb(0x2F7BFF, 0)),
                         startCenter: CGPoint(x: 512, y: 625), startRadius: 0,
                         endCenter: CGPoint(x: 512, y: 625), endRadius: 360, options: [])

    // Rays that fade from bright to dim
    c.setLineCap(.round)
    c.setLineWidth(30)
    for i in 0..<5 {
        let angle = CGFloat(150 - 30 * i) * .pi / 180
        let direction = CGPoint(x: cos(angle), y: sin(angle))
        c.setStrokeColor(rgb(0x9CC8FF, [1, 0.8, 0.58, 0.38, 0.2][i]))
        c.move(to: CGPoint(x: 512 + direction.x * 190, y: 622 + direction.y * 105))
        c.addLine(to: CGPoint(x: 512 + direction.x * 262, y: 622 + direction.y * 185))
        c.strokePath()
    }

    // Controller body
    let body = CGMutablePath()
    body.move(to: CGPoint(x: 350, y: 610))
    body.addLine(to: CGPoint(x: 674, y: 610))
    body.addCurve(to: CGPoint(x: 806, y: 500), control1: CGPoint(x: 750, y: 610), control2: CGPoint(x: 788, y: 570))
    body.addCurve(to: CGPoint(x: 846, y: 280), control1: CGPoint(x: 826, y: 425), control2: CGPoint(x: 850, y: 340))
    body.addCurve(to: CGPoint(x: 726, y: 262), control1: CGPoint(x: 842, y: 205), control2: CGPoint(x: 765, y: 195))
    body.addCurve(to: CGPoint(x: 630, y: 362), control1: CGPoint(x: 696, y: 315), control2: CGPoint(x: 680, y: 362))
    body.addLine(to: CGPoint(x: 394, y: 362))
    body.addCurve(to: CGPoint(x: 298, y: 262), control1: CGPoint(x: 344, y: 362), control2: CGPoint(x: 328, y: 315))
    body.addCurve(to: CGPoint(x: 178, y: 280), control1: CGPoint(x: 259, y: 195), control2: CGPoint(x: 182, y: 205))
    body.addCurve(to: CGPoint(x: 218, y: 500), control1: CGPoint(x: 174, y: 340), control2: CGPoint(x: 198, y: 425))
    body.addCurve(to: CGPoint(x: 350, y: 610), control1: CGPoint(x: 236, y: 570), control2: CGPoint(x: 274, y: 610))
    body.closeSubpath()
    c.saveGState()
    c.addPath(body)
    c.clip()
    c.drawLinearGradient(gradient(rgb(0xF4F7FF), rgb(0xA9B4D0)), start: CGPoint(x: 512, y: 610),
                         end: CGPoint(x: 512, y: 210), options: [])
    c.restoreGState()

    // Direction pad, buttons and sticks
    c.setFillColor(rgb(0x1B2545))
    c.addPath(CGPath(roundedRect: CGRect(x: 265, y: 478, width: 110, height: 36), cornerWidth: 10, cornerHeight: 10, transform: nil))
    c.addPath(CGPath(roundedRect: CGRect(x: 302, y: 441, width: 36, height: 110), cornerWidth: 10, cornerHeight: 10, transform: nil))
    c.fillPath()
    for (dx, dy) in [(0, 40), (0, -40), (40, 0), (-40, 0)] {
        c.fillEllipse(in: CGRect(x: 704 + dx - 19, y: 496 + dy - 19, width: 38, height: 38))
    }
    for x in [424, 600] { c.fillEllipse(in: CGRect(x: x - 42, y: 378, width: 84, height: 84)) }

    // Light bar
    c.setShadow(offset: .zero, blur: 50, color: rgb(0x2F7BFF))
    c.setFillColor(rgb(0x2F7BFF))
    c.addPath(CGPath(roundedRect: CGRect(x: 397, y: 582, width: 230, height: 52), cornerWidth: 26, cornerHeight: 26, transform: nil))
    c.fillPath()
}

let folder = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = points * scale
        let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
        draw(context)
        let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
    }
}
