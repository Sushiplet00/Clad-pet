// Dibuja el ícono de la app (Clad en pixel art) y lo deja en un .iconset para iconutil
//
// Diseño (2026-12-13): Clad en primer plano, en rojo bermellón, sobre un fondo avena claro, con aire arriba
// para que contraste. Es el mismo sprite que PetDrawing.swift (quieto, mirando al frente) en su grilla de 19 de ancho.
//
// Geometría según la plantilla de íconos de macOS: lienzo de 1024, cuadrado redondeado de 824 con 100 de margen,
// esquinas de 185 y una sombra suave debajo. Para que el pixel art no se vea borroso, cada celda mide un número
// entero de pixeles en cada tamaño (48 px a 1024, 24 a 512… 3 a 64) y todo cae en pixeles enteros, sin suavizado.
// A 32 px la celda mide 1 px, y a 16 px se dibuja una versión simplificada (sin brazos ni sombra) porque no cabe entero.
import Cocoa

let vermilion = NSColor(srgbRed: 227 / 255, green: 66 / 255, blue: 52 / 255, alpha: 1)   // #E34234
let vermilionDark = NSColor(srgbRed: 186 / 255, green: 54 / 255, blue: 43 / 255, alpha: 1) // patas: 18 % más oscuro, como en la app
let ink = NSColor(srgbRed: 0.10, green: 0.09, blue: 0.08, alpha: 1)                         // ojos
let oatTop = NSColor(srgbRed: 246 / 255, green: 240 / 255, blue: 228 / 255, alpha: 1)       // avena claro, arriba
let oatBottom = NSColor(srgbRed: 234 / 255, green: 224 / 255, blue: 204 / 255, alpha: 1)    // y un poco más tostado abajo
let floorShadow = NSColor(srgbRed: 120 / 255, green: 92 / 255, blue: 60 / 255, alpha: 0.18)

func render(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: size, height: size)       // 1 punto = 1 pixel, para que las cuentas sean en pixeles
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(size) / 1024

    // Fondo: cuadrado redondeado de la plantilla de macOS, con su sombra
    let bg = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let path = NSBezierPath(roundedRect: bg, xRadius: 185 * s, yRadius: 185 * s)
    if size >= 64 {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: 0.28)
        shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
        shadow.shadowBlurRadius = 18 * s
        shadow.set()
        oatBottom.setFill(); path.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGradient(starting: oatTop, ending: oatBottom)!.draw(in: path, angle: -90)

    // Clad: celdas enteras, sin suavizado
    NSGraphicsContext.current?.shouldAntialias = false
    let tiny = size < 32
    let u = max(1, (48 * s).rounded(.down))
    let ox = (512 * s - 9.5 * u).rounded()                       // el cuerpo (x 5…13) queda centrado
    let oy = tiny ? (100 * s + 1).rounded() : (174 * s).rounded()  // la fila 0 (sombra) cerca del borde de abajo
    func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) {
        c.setFill(); NSRect(x: ox + x * u, y: oy + y * u, width: w * u, height: h * u).fill()
    }
    if tiny {
        // 16 px: cuerpo, hombros, una fila de patas y ojos de un pixel
        px(7, 1, 2, 1, vermilionDark); px(10, 1, 2, 1, vermilionDark)
        px(5, 2, 9, 8, vermilion)
        px(4, 4, 1, 2, vermilion); px(14, 4, 1, 2, vermilion)
        px(7, 6, 1, 1, ink); px(11, 6, 1, 1, ink)
    } else {
        px(4, 0, 11, 1, floorShadow)                                     // sombra en el piso
        px(7, 2, 2, 1, vermilionDark); px(10, 2, 2, 1, vermilionDark)    // patas: arriba oscuro…
        px(7, 1, 2, 1, vermilion); px(10, 1, 2, 1, vermilion)            // …y el pie del color del cuerpo
        px(5, 3, 9, 9, vermilion)                                        // cuerpo
        px(4, 5, 1, 2, vermilion); px(14, 5, 1, 2, vermilion)            // hombros
        px(3, 5, 1, 2, vermilion); px(15, 5, 1, 2, vermilion)            // manos
        px(7, 7, 1, 2, ink); px(11, 7, 1, 2, ink)                        // ojos
    }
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
// Para mirarlo sin instalar: ./build/make-icon build/Icon.iconset && open build/Icon.iconset/icon_512x512@2x.png
