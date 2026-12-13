// Dibuja el ícono de la app (Clad en pixel art) y lo deja en un .iconset para iconutil
//
// Diseño (2026-12-13, según la captura de referencia de Chris): primer plano de Clad recortado, la cara llena el
// ícono de lado a lado y la banda de los brazos toca el borde de abajo; arriba queda una franja de avena claro para
// que contraste. Es el sprite de PetDrawing.swift (quieto, mirando al frente) en su grilla de 19 de ancho:
// cuerpo x 5…13 y 3…11, banda de brazos x 3…15 y 5…6, ojos x 7 y x 11, y 7…8.
//
// Geometría según la plantilla de íconos de macOS: lienzo de 1024, cuadrado redondeado de 824 con 100 de margen,
// esquinas de 185 y una sombra suave debajo. Clad se recorta con esa forma. Para que el pixel art no se vea borroso,
// cada celda mide un número entero de pixeles en cada tamaño (89 px a 1024, 44 a 512, 22, 11, 5, 3 a 32 y 1 a 16) y todo cae en
// pixeles enteros, sin suavizado; solo el borde redondeado va suavizado.
import Cocoa

let vermilion = NSColor(srgbRed: 210 / 255, green: 79 / 255, blue: 62 / 255, alpha: 1)    // #D24F3E, el de la referencia
let ink = NSColor(srgbRed: 26 / 255, green: 23 / 255, blue: 20 / 255, alpha: 1)            // ojos
let oatTop = NSColor(srgbRed: 243 / 255, green: 238 / 255, blue: 226 / 255, alpha: 1)      // avena claro, arriba
let oatBottom = NSColor(srgbRed: 236 / 255, green: 228 / 255, blue: 212 / 255, alpha: 1)   // y un poco más tostado abajo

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

    // Clad, recortado por la forma del ícono: celdas enteras, sin suavizado
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    NSGraphicsContext.current?.shouldAntialias = false
    var u = max(1, (89 * s).rounded(.down))
    // A 32 px la celda entera más chica deja a Clad angosto: se sube una y el recorte se come los costados.
    // A 16 px no: con 2 px por celda ya no queda la franja de avena de arriba.
    if size >= 32 && 9 * u < 0.8 * 824 * s { u += 1 }
    let ox = (512 * s - 9.5 * u).rounded()                // el cuerpo (x 5…13) queda centrado
    let oy = (100 * s).rounded() - 5 * u                  // la banda de los brazos (y 5…6) termina en el borde de abajo
    func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) {
        c.setFill(); NSRect(x: ox + x * u, y: oy + y * u, width: w * u, height: h * u).fill()
    }
    px(5, 0, 9, 12, vermilion)                            // cuerpo (lo de abajo queda fuera del ícono)
    px(0, 5, 19, 2, vermilion)                            // banda de los brazos, de borde a borde
    px(7, 7, 1, 2, ink); px(11, 7, 1, 2, ink)             // ojos
    NSGraphicsContext.restoreGraphicsState()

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
