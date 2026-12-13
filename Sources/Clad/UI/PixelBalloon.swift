import Cocoa

// MARK: - Globo pixel: una sola forma para todo lo que dice Clad (maqueta "Globos pixel", 2026-12-11)
//
// Borde de un pixel grueso, esquinas recortadas en escalera, sombra abajo en el color de su cuerpo y una cola en
// escalera hacia Clad. La forma se arma como una máscara en una grilla de `p` puntos, así el borde, la sombra y la cola
// salen solos para cualquier silueta: globo (chat, ficha de acción, avisos sobre la cabeza) o nube (mientras piensa).
// En modo oscuro se invierte: relleno café oscuro y borde claro.

enum PixelBalloon {
    static let p: CGFloat = 2                     // tamaño del pixel de los globos (fijo: no cambia con el tamaño de Clad)
    static let tailRows = 4                       // filas de la cola bajo el globo (más la sombra)

    enum Shape { case speech, cloud }

    static func isDark(_ v: NSView) -> Bool { v.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    static func fill(dark: Bool) -> NSColor { dark ? NSColor(srgbRed: 0.16, green: 0.145, blue: 0.13, alpha: 1) : NSColor(white: 0.995, alpha: 1) }
    static func border(dark: Bool) -> NSColor { dark ? NSColor(srgbRed: 0.94, green: 0.92, blue: 0.87, alpha: 1) : ink }
    static func shadow(dark: Bool) -> NSColor { PetLook.body.withAlphaComponent(dark ? 0.55 : 0.45) }
    /// Texto secundario y la ficha gris de lo que escribiste
    static func dim(dark: Bool) -> NSColor { dark ? NSColor(white: 0.62, alpha: 1) : NSColor(white: 0.45, alpha: 1) }
    static func chip(dark: Bool) -> NSColor { dark ? NSColor(white: 0.27, alpha: 1) : NSColor(srgbRed: 0.925, green: 0.918, blue: 0.905, alpha: 1) }
    static func text(dark: Bool) -> NSColor { dark ? NSColor(white: 0.95, alpha: 1) : ink }

    /// Dibuja la forma ocupando `bounds`: el cuerpo arriba y `tailRows + 1` filas abajo para la cola (o los circulitos
    /// de la nube) y la sombra. `tailX` es dónde cae la cola, medido desde la izquierda.
    static func draw(in bounds: NSRect, shape: Shape, tailX: CGFloat?, dark: Bool) {
        let cols = Int(bounds.width / p), rows = Int(bounds.height / p)
        guard cols > 8, rows > tailRows + 6 else { return }
        let bottom = tailRows + 1                 // primera fila del cuerpo (contando desde abajo)
        let bodyRows = rows - bottom
        var mask = [[Bool]](repeating: [Bool](repeating: false, count: cols), count: rows)

        switch shape {
        case .speech:
            // rectángulo con esquinas en escalera de dos peldaños
            for r in 0..<bodyRows {
                let edge = min(r, bodyRows - 1 - r)
                let inset = edge == 0 ? 2 : edge == 1 ? 1 : 0
                for c in inset..<(cols - inset) { mask[bottom + r][c] = true }
            }
        case .cloud:
            // bultitos chicos todo alrededor: círculos de radio fijo en el borde de un rectángulo
            let w = Double(cols), h = Double(bodyRows)
            let r = max(5, min(10, h * 0.19))                // radio de cada bulto, en pixeles del globo
            let step = r * 1.8                                // separación: deja una muesca visible entre bultos
            var circles: [(x: Double, y: Double, r: Double)] = []
            var x = r + 0.5
            while x <= w - r - 0.5 {                          // arriba y abajo, alternando un poco el tamaño
                let k = circles.count / 2
                let rr = k % 2 == 0 ? r : r * 0.85
                circles.append((x, h - rr - 0.5, rr)); circles.append((x + step / 2, rr + 0.5, rr))
                x += step
            }
            var y = r * 1.6
            while y <= h - r * 1.6 {                          // costados
                circles.append((r + 0.5, y, r)); circles.append((w - r - 0.5, y, r))
                y += step
            }
            for row in 0..<bodyRows {
                let py = Double(row) + 0.5
                for c in 0..<cols {
                    let px = Double(c) + 0.5
                    var inside = px > r && px < w - r && py > r && py < h - r
                    if !inside { inside = circles.contains { pow(px - $0.x, 2) + pow(py - $0.y, 2) <= $0.r * $0.r } }
                    if inside { mask[bottom + row][c] = true }
                }
            }
        }

        let border = border(dark: dark), fill = fill(dark: dark), shadow = shadow(dark: dark)
        func cell(_ c: Int, _ r: Int) -> Bool { r >= 0 && r < rows && c >= 0 && c < cols && mask[r][c] }
        func run(_ r: Int, _ c0: Int, _ c1: Int, _ color: NSColor) {
            guard c1 > c0 else { return }
            color.setFill()
            NSRect(x: bounds.minX + CGFloat(c0) * p, y: bounds.minY + CGFloat(r) * p, width: CGFloat(c1 - c0) * p, height: p).fill()
        }

        // sombra: la fila justo bajo el borde de abajo de cada columna
        for c in 0..<cols {
            if let low = (bottom..<rows).first(where: { mask[$0][c] }), low - 1 >= 0 { run(low - 1, c, c + 1, shadow) }
        }
        // borde = celdas de la máscara con algún vecino afuera; relleno = el resto
        for r in 0..<rows {
            for c in 0..<cols where mask[r][c] {
                let edge = !cell(c - 1, r) || !cell(c + 1, r) || !cell(c, r - 1) || !cell(c, r + 1)
                run(r, c, c + 1, edge ? border : fill)
            }
        }

        // cola o circulitos
        guard let tx = tailX else { return }
        let tc = min(max(Int(tx / p), 6), cols - 6)
        switch shape {
        case .speech:
            // escalera hacia abajo a la izquierda; abre el borde de abajo para que el relleno siga
            let rowsSpec: [(b0: Int, b1: Int, f0: Int, f1: Int)] = [(-2, 2, -1, 1), (-3, 1, -2, 0), (-4, 0, -3, -1), (-5, -2, 0, 0)]
            run(bottom, tc - 1, tc + 1, fill)
            for (i, s) in rowsSpec.enumerated() {
                let r = bottom - 1 - i
                guard r >= 0 else { break }
                run(r, tc + s.b0, tc + s.b1, border)
                run(r, tc + s.f0, tc + s.f1, fill)
            }
        case .cloud:
            // dos burbujitas que suben desde la cabeza: una de 3×3 con hueco y una de 2×2
            run(bottom - 1, tc - 1, tc + 2, border); run(bottom - 3, tc - 1, tc + 2, border)
            run(bottom - 2, tc - 1, tc, border); run(bottom - 2, tc + 1, tc + 2, border); run(bottom - 2, tc, tc + 1, fill)
            run(bottom - 4, tc - 4, tc - 2, border); run(bottom - 5, tc - 4, tc - 2, border)
        }
    }
}
