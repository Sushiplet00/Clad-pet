// Dibuja el ícono de la app (Mini Claude en pixel art) y lo deja en Icon.icns
import Cocoa

func render(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(size) / 1024
    // fondo: cuadrado redondeado como los íconos de macOS
    let bg = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let path = NSBezierPath(roundedRect: bg, xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: NSColor(srgbRed: 0.98, green: 0.95, blue: 0.89, alpha: 1),
               ending: NSColor(srgbRed: 0.93, green: 0.87, blue: 0.78, alpha: 1))!.draw(in: path, angle: -90)
    NSGraphicsContext.current?.shouldAntialias = false
    let orange = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
    let ink = NSColor(srgbRed: 0.10, green: 0.09, blue: 0.08, alpha: 1)
    let u = 40 * s, ox = 512 * s - 8 * u, oy = 330 * s
    func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) {
        c.setFill(); NSRect(x: ox + x * u, y: oy + y * u, width: w * u, height: h * u).fill()
    }
    px(3, -1, 10, 1, NSColor(white: 0, alpha: 0.12))                       // sombra
    px(2, 4, 12, 7, orange)                                                  // cuerpo
    px(0, 6, 2, 2, orange); px(14, 6, 2, 2, orange)                          // brazos
    for x in [3, 5, 10, 12] { px(CGFloat(x), 0, 1, 4, orange) }              // patitas
    px(4, 7, 2, 2, ink); px(10, 7, 2, 2, ink)                                // ojos
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for (pt, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for k in scales {
        let name = k == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
        try! render(pt * k).write(to: set.appendingPathComponent(name))
    }
}
