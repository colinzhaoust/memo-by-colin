// Lays window snapshots out on a soft gradient "desktop" with rounded corners and shadows.
// Usage: compose <spec.json> <out.png>
// spec: {"size": [w, h], "items": [{"img": path, "x": .., "y": .., "w": .., "h": .., "fill": "#ffffff"?, "title": "All Notes"?}]}
// Coordinates are points from the top-left; output is 2x.
import AppKit

struct Item: Decodable {
    let img: String
    let x, y: Double
    let w, h: Double?
    let fill: String?
    let title: String?
    let cropH: Double? // show only the top part of the image, in points
}
struct Spec: Decodable {
    let size: [Double]
    let items: [Item]
}

func color(_ hex: String) -> NSColor {
    var v: UInt64 = 0
    Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
    return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

let args = CommandLine.arguments
let spec = try! JSONDecoder().decode(Spec.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let W = spec.size[0], H = spec.size[1]
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * 2), pixelsHigh: Int(H * 2), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Backdrop: a soft diagonal gradient with rounded corners.
let canvas = NSRect(x: 0, y: 0, width: W, height: H)
let backdrop = NSBezierPath(roundedRect: canvas, xRadius: 24, yRadius: 24)
NSGradient(colors: [color("#c9d6ff"), color("#e2d4f5"), color("#fde2d0")])!.draw(in: backdrop, angle: -35)

for it in spec.items {
    guard let img = NSImage(contentsOfFile: it.img) else { print("missing", it.img); continue }
    let titleH: Double = it.title == nil ? 0 : 28
    let w = it.w ?? Double(img.size.width)
    let shownH = it.cropH ?? it.h ?? Double(img.size.height)
    let h = shownH + titleH
    let r = NSRect(x: it.x, y: H - it.y - h, width: w, height: h) // flip to bottom-left origin
    let radius: CGFloat = 12
    let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)

    // Two shadows: a wide soft one and a tight contact one.
    for (blur, dy, a) in [(28.0, -10.0, 0.18), (3.0, -1.0, 0.18)] {
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow()
        s.shadowBlurRadius = blur
        s.shadowOffset = NSSize(width: 0, height: dy)
        s.shadowColor = NSColor.black.withAlphaComponent(a)
        s.set()
        (it.fill.map(color) ?? NSColor.white).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    (it.fill.map(color) ?? NSColor.white).setFill()
    r.fill()
    if let title = it.title {
        // A plain window title bar with the three window buttons.
        let bar = NSRect(x: r.minX, y: r.maxY - titleH, width: w, height: titleH)
        color("#f3f3f3").setFill()
        bar.fill()
        for (i, c) in ["#ff5f57", "#febc2e", "#28c840"].enumerated() {
            color(c).setFill()
            NSBezierPath(ovalIn: NSRect(x: bar.minX + 12 + Double(i) * 20, y: bar.midY - 6, width: 12, height: 12)).fill()
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                                                    .foregroundColor: NSColor(white: 0.25, alpha: 1)]
        let t = NSAttributedString(string: title, attributes: attrs)
        let ts = t.size()
        t.draw(at: NSPoint(x: bar.midX - ts.width / 2, y: bar.midY - ts.height / 2))
        color("#dedede").setFill()
        NSRect(x: r.minX, y: bar.minY - 0.5, width: w, height: 0.5).fill()
    }
    if let crop = it.cropH {
        let src = NSRect(x: 0, y: Double(img.size.height) - crop, width: Double(img.size.width), height: crop)
        img.draw(in: NSRect(x: r.minX, y: r.minY, width: w, height: shownH), from: src, operation: .sourceOver, fraction: 1)
    } else {
        img.draw(in: NSRect(x: r.minX, y: r.minY, width: w, height: shownH))
    }
    NSGraphicsContext.restoreGraphicsState()

    // A hairline edge, like a real window.
    NSColor.black.withAlphaComponent(0.10).setStroke()
    path.lineWidth = 0.5
    path.stroke()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
