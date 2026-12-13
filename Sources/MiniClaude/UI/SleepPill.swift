import Cocoa

// MARK: - Pill en la barra de menús: un clic lo duerme o lo despierta

final class SleepPill: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    unowned let pet: Pet

    init(pet: Pet) {
        self.pet = pet
        super.init()
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.toolTip = "Clad: clic para dormirlo o despertarlo"
        update(asleep: pet.sleepMode)
    }

    /// Mientras dicta, la pill es el botón para detenerlo
    @objc func toggle() { if pet.dictation.listening { pet.dictation.stop() } else { pet.toggleSleep() } }

    /// Dibuja la pill: cápsula oscura con un Mini Claude pixelado y el estado
    func update(asleep: Bool) {
        let listening = pet.dictation.listening
        item.button?.toolTip = listening ? "Clad te está escuchando: clic para detenerlo"
                                         : "Clad: clic para dormirlo o despertarlo"
        let text = listening ? "Escuchando" : (asleep ? "Durmiendo" : "Despierto")
        let tint = listening ? NSColor.systemRed : (asleep ? NSColor(srgbRed: 0.62, green: 0.72, blue: 1.0, alpha: 1) : orange)
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]   // blanco: se lee sobre el fondo oscuro de la pill
        let tw = ceil((text as NSString).size(withAttributes: attrs).width)
        let h: CGFloat = 22, iconW: CGFloat = 14
        let size = NSSize(width: 8 + iconW + 5 + tw + 9, height: h)
        let img = NSImage(size: size, flipped: false) { r in
            NSColor(white: 0.08, alpha: 0.55).setFill()
            NSBezierPath(roundedRect: r.insetBy(dx: 0, dy: 1), xRadius: (h - 2) / 2, yRadius: (h - 2) / 2).fill()
            // Mini Claude en miniatura (unidad de 1 punto)
            NSGraphicsContext.current?.shouldAntialias = false
            let ox: CGFloat = 9, oy: CGFloat = 4
            func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ hh: CGFloat, _ c: NSColor) { c.setFill(); NSRect(x: ox + x, y: oy + y, width: w, height: hh).fill() }
            // La misma forma de la hoja de sprites, con pixeles de 1 punto (13 de ancho)
            let character = PetCharacter.current
            if !character.builtIn, let f = character.frame(asleep ? .sleep : .idle, t: 0) {
                // Otro personaje: su pose quieta (o durmiendo), recortada y achicada para que quepa
                var minX = f.width, maxX = -1, minY = f.height, maxY = -1
                for y in 0..<f.height { for x in 0..<f.width where f.at(x, y) != nil {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                } }
                if maxX >= 0 {
                    let w = CGFloat(maxX - minX + 1), hh = CGFloat(maxY - minY + 1)
                    let cell = min(1, iconW / w, 14 / hh)
                    let x0 = ox + (iconW - w * cell) / 2
                    for y in minY...maxY { for x in minX...maxX {
                        guard let k = f.at(x, y) else { continue }
                        switch k {
                        case .body: PetLook.body.setFill()
                        case .legs: PetLook.legs.setFill()
                        case .eyes: PetLook.eyes.setFill()
                        case .fixed(let c): c.setFill()
                        }
                        NSRect(x: x0 + CGFloat(x - minX) * cell, y: oy + CGFloat(y - minY) * cell, width: cell, height: cell).fill()
                    } }
                }
                if listening { px(11, 10, 3, 3, .systemRed) }
                NSGraphicsContext.current?.shouldAntialias = true
                (text as NSString).draw(at: NSPoint(x: ox + iconW + 5, y: (h - font.capHeight) / 2 - 3), withAttributes: attrs)
                return true
            }
            let skin = listening || asleep ? tint : PetLook.body     // despierto: el color que elegiste en Apariencia
            let feet = listening || asleep ? tint.blended(withFraction: 0.25, of: .black) ?? tint : PetLook.legs
            px(4, 1, 2, 1, feet); px(7, 1, 2, 1, feet)                // patas
            px(4, 0, 2, 1, skin); px(7, 0, 2, 1, skin)
            px(2, 2, 9, asleep ? 8 : 9, skin)                         // cabeza y cintura
            px(0, 4, 13, 2, skin)                                     // banda de los brazos, recta (sin escalón)
            let eye = listening || asleep ? NSColor(white: 0.08, alpha: 1) : PetLook.eyes
            if asleep {
                px(3, 6, 2, 1, eye); px(8, 6, 2, 1, eye)              // ojos cerrados
                let cap = NSColor(srgbRed: 0.37, green: 0.49, blue: 0.80, alpha: 1)
                px(2, 10, 9, 1, .white); px(3, 11, 7, 1, cap); px(5, 12, 7, 1, cap); px(12, 11, 2, 2, .white)
            } else {
                px(4, 6, 1, 2, eye); px(8, 6, 1, 2, eye)
            }
            if listening { px(11, 10, 3, 3, .systemRed) }     // punto rojo de "grabando"
            NSGraphicsContext.current?.shouldAntialias = true
            (text as NSString).draw(at: NSPoint(x: ox + iconW + 5, y: (h - font.capHeight) / 2 - 3), withAttributes: attrs)
            return true
        }
        img.isTemplate = false
        item.button?.image = img
    }
}
