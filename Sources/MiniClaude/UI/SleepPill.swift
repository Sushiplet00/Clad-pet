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
        item.button?.toolTip = "Mini Claude: clic para dormirlo o despertarlo"
        update(asleep: pet.sleepMode)
    }

    /// Mientras dicta, la pill es el botón para detenerlo
    @objc func toggle() { if pet.dictation.listening { pet.dictation.stop() } else { pet.toggleSleep() } }

    /// Dibuja la pill: cápsula oscura con un Mini Claude pixelado y el estado
    func update(asleep: Bool) {
        let listening = pet.dictation.listening
        item.button?.toolTip = listening ? "Mini Claude te está escuchando: clic para detenerlo"
                                         : "Mini Claude: clic para dormirlo o despertarlo"
        let text = listening ? "Escuchando" : (asleep ? "Durmiendo" : "Despierto")
        let tint = listening ? NSColor.systemRed : (asleep ? NSColor(srgbRed: 0.62, green: 0.72, blue: 1.0, alpha: 1) : orange)
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: tint]
        let tw = ceil((text as NSString).size(withAttributes: attrs).width)
        let h: CGFloat = 22, iconW: CGFloat = 16
        let size = NSSize(width: 8 + iconW + 5 + tw + 9, height: h)
        let img = NSImage(size: size, flipped: false) { r in
            NSColor(white: 0.08, alpha: 0.55).setFill()
            NSBezierPath(roundedRect: r.insetBy(dx: 0, dy: 1), xRadius: (h - 2) / 2, yRadius: (h - 2) / 2).fill()
            // Mini Claude en miniatura (unidad de 1 punto)
            NSGraphicsContext.current?.shouldAntialias = false
            let ox: CGFloat = 8, oy: CGFloat = 5
            func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ hh: CGFloat, _ c: NSColor) { c.setFill(); NSRect(x: ox + x, y: oy + y, width: w, height: hh).fill() }
            px(2, 2, 12, asleep ? 6 : 7, tint)                // cuerpo
            px(0, 4, 2, 2, tint); px(14, 4, 2, 2, tint)       // brazos
            px(3, 0, 1, 2, tint); px(5, 0, 1, 2, tint); px(10, 0, 1, 2, tint); px(12, 0, 1, 2, tint)
            let eye = NSColor(white: 0.08, alpha: 1)
            if asleep {
                px(4, 4, 2, 1, eye); px(10, 4, 2, 1, eye)     // ojos cerrados
                let cap = NSColor(srgbRed: 0.30, green: 0.40, blue: 0.75, alpha: 1)
                px(3, 8, 10, 1, .white); px(4, 9, 8, 1, cap); px(7, 10, 6, 1, cap); px(12, 9, 3, 1, cap); px(14, 8, 2, 2, .white)
            } else {
                px(4, 4, 2, 2, eye); px(10, 4, 2, 2, eye)
            }
            if listening { px(15, 9, 3, 3, .systemRed) }      // punto rojo de "grabando"
            NSGraphicsContext.current?.shouldAntialias = true
            (text as NSString).draw(at: NSPoint(x: ox + iconW + 5, y: (h - font.capHeight) / 2 - 3), withAttributes: attrs)
            return true
        }
        img.isTemplate = false
        item.button?.image = img
    }
}
