import Cocoa

// MARK: - Apariencia de Clad: color, tamaño y a qué distancia reacciona al puntero (Ajustes → Apariencia)
//
// Todo el pixel art se dibuja en una grilla de U puntos: cambiar el tamaño es cambiar U (y con él W y H).
// Las patas van un tono más oscuro que el cuerpo; con colores oscuros los ojos son claros para que se vean.

/// Tamaño de un "pixel" de Clad (antes una constante de 3.5)
var U: CGFloat { PetLook.unit }
/// Ancho de la ventana de Clad (impar: el cuerpo de 9 y 11 pixeles queda centrado; las herramientas caben al costado)
var W: CGFloat { 19 * U }
/// Alto (incluye espacio arriba para el gorro, la cuerda y el cartel)
var H: CGFloat { 26 * U }

enum PetLook {
    struct Palette {
        let id: String, name: String
        let body: NSColor, eyes: NSColor
        /// Patas propias (solo personajes de carpeta con colores fijos); si no, el cuerpo un poco más oscuro
        var legsOverride: NSColor? = nil
        var legs: NSColor { legsOverride ?? body.blended(withFraction: 0.18, of: .black) ?? body }
    }

    static let palettes: [Palette] = [
        Palette(id: "neutro", name: "Neutro", body: NSColor(srgbRed: 0.66, green: 0.64, blue: 0.60, alpha: 1), eyes: ink),
        Palette(id: "coral", name: "Rojo coral", body: orange, eyes: ink),
        Palette(id: "azul", name: "Azul", body: NSColor(srgbRed: 0.31, green: 0.53, blue: 0.83, alpha: 1), eyes: ink),
        Palette(id: "verde", name: "Verde", body: NSColor(srgbRed: 0.42, green: 0.66, blue: 0.38, alpha: 1), eyes: ink),
        Palette(id: "amarillo", name: "Amarillo", body: NSColor(srgbRed: 0.91, green: 0.78, blue: 0.30, alpha: 1), eyes: ink),
        Palette(id: "marino", name: "Azul marino", body: NSColor(srgbRed: 0.15, green: 0.19, blue: 0.37, alpha: 1),
                eyes: NSColor(white: 0.93, alpha: 1)),
        Palette(id: "negro", name: "Negro", body: NSColor(white: 0.13, alpha: 1), eyes: NSColor(white: 0.93, alpha: 1)),
    ]

    static var colorID: String {
        get { UserDefaults.standard.string(forKey: "colorClad") ?? "neutro" }
        set { UserDefaults.standard.set(newValue, forKey: "colorClad"); cachedPalette = nil }
    }
    private static var cachedPalette: Palette?
    /// Al cambiar de personaje: el nuevo puede traer sus propios colores
    static func paletteChanged() { cachedPalette = nil }
    /// La paleta con que se dibuja: la elegida en Color o, si el personaje no acepta color, la suya
    static var palette: Palette {
        if let p = cachedPalette { return p }
        let character = PetCharacter.current
        let p = !character.acceptsColor && character.palette != nil ? character.palette!
            : colorID == "propio" ? custom : (palettes.first { $0.id == colorID } ?? palettes[0])
        cachedPalette = p
        return p
    }
    /// Color elegido con los lápices de macOS (ver ColorPicker): los ojos se aclaran si el cuerpo es oscuro
    static var custom: Palette {
        let hex = UserDefaults.standard.string(forKey: "colorCladPropio") ?? "A9A399"
        let v = Int(hex, radix: 16) ?? 0xA9A399
        let c = NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        let lum = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
        return Palette(id: "propio", name: "Otro color", body: c, eyes: lum < 0.35 ? NSColor(white: 0.93, alpha: 1) : ink)
    }
    static func setCustom(_ color: NSColor) {
        guard let c = color.usingColorSpace(.sRGB) else { return }
        let v = (Int((c.redComponent * 255).rounded()) << 16) | (Int((c.greenComponent * 255).rounded()) << 8) | Int((c.blueComponent * 255).rounded())
        UserDefaults.standard.set(String(format: "%06X", v), forKey: "colorCladPropio")
        colorID = "propio"
    }

    static var body: NSColor { palette.body }
    static var legs: NSColor { palette.legs }
    static var eyes: NSColor { palette.eyes }

    // Tamaño
    static let sizes: [(id: String, label: String, unit: CGFloat)] = [("chico", "Chico", 2.5), ("normal", "Normal", 3.5), ("grande", "Grande", 4.5)]
    static var sizeID: String {
        get { UserDefaults.standard.string(forKey: "tamanoClad") ?? "normal" }
        set { UserDefaults.standard.set(newValue, forKey: "tamanoClad"); unit = loadUnit() }
    }
    /// Guardado en memoria: U se lee miles de veces por segundo al dibujar
    private(set) static var unit: CGFloat = loadUnit()
    private static func loadUnit() -> CGFloat {
        let id = UserDefaults.standard.string(forKey: "tamanoClad") ?? "normal"
        return sizes.first { $0.id == id }?.unit ?? 3.5
    }

    // A qué distancia del puntero reacciona (lo persigue, se despierta). "Solo encima" casi no se mueve por el cursor.
    static let reaches: [(id: String, label: String, short: String, radius: CGFloat)] = [
        ("encima", "Solo si pasas encima", "Encima", 35), ("cerca", "Cerca", "Cerca", 90),
        ("normal", "Normal", "Normal", 150), ("lejos", "Lejos", "Lejos", 250)]
    static var reachID: String {
        get { UserDefaults.standard.string(forKey: "alcanceClad") ?? "normal" }
        set { UserDefaults.standard.set(newValue, forKey: "alcanceClad") }
    }
    static var reach: CGFloat { reaches.first { $0.id == reachID }?.radius ?? 150 }

    /// Un Clad en miniatura para las burbujas del selector ("o" cuerpo, "e" ojos)
    static let miniIcon = [                    // la misma silueta de la hoja de sprites, simplificada
        "..ooooooooo..",
        "..ooooooooo..",
        ".oooeoooeoooo",
        ".oooeoooeoooo",
        "oooooooooooo.",
        "..ooooooooo..",
        "....oo.oo...."]
}

extension Pet {
    /// Cambia el tamaño de la ventana de Clad sin moverle los pies (después de elegir otro tamaño)
    func applySize() {
        let f = NSRect(x: center.x - W / 2, y: center.y, width: W, height: H)
        win.setFrame(f, display: false)
        frame = NSRect(x: 0, y: 0, width: W, height: H)
        clamp()
        win.setFrameOrigin(NSPoint(x: center.x - W / 2, y: center.y))
        updateBubble()
        needsDisplay = true
    }
}
