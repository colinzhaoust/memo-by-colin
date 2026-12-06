// Draws the app icon: a yellow sticky note with a folded corner and a few text lines.
import AppKit

let out = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let r = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.015)
    shadow.shadowBlurRadius = s * 0.03
    shadow.set()
    let path = NSBezierPath(roundedRect: r, xRadius: s * 0.13, yRadius: s * 0.13)
    let grad = NSGradient(starting: NSColor(srgbRed: 1.0, green: 0.93, blue: 0.66, alpha: 1),
                          ending: NSColor(srgbRed: 0.98, green: 0.82, blue: 0.36, alpha: 1))!
    grad.draw(in: path, angle: -90)
    NSShadow().set()
    NSColor(srgbRed: 0.45, green: 0.35, blue: 0.12, alpha: 0.55).setFill()
    let lineH = s * 0.035
    for (i, w) in [0.56, 0.48, 0.52, 0.32].enumerated() {
        let y = r.maxY - s * 0.26 - CGFloat(i) * s * 0.12
        NSBezierPath(roundedRect: NSRect(x: r.minX + s * 0.12, y: y, width: s * CGFloat(w), height: lineH),
                     xRadius: lineH / 2, yRadius: lineH / 2).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! draw(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! draw(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
