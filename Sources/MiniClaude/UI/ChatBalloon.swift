import Cocoa

// MARK: - El chat como globo pixel sobre la cabeza de Clad (ver PixelBalloon y la maqueta "Globos pixel")
//
// Lo tuyo arriba a la derecha en una fichita gris, lo suyo debajo, el campo de escribir dentro del globo tras una línea
// punteada. Mientras piensa, el globo pasa a ser una nube con tu pregunta en gris y tres puntitos.

/// Panel sin marco que igual puede recibir el teclado; Esc lo cierra
final class ChatPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
}

final class ChatBalloonView: NSView {
    static let width: CGFloat = 340
    static var margin: CGFloat { PixelBalloon.p + 12 }                 // borde + aire
    static var innerWidth: CGFloat { width - 2 * margin }
    static var tailSpace: CGFloat { CGFloat(PixelBalloon.tailRows + 1) * PixelBalloon.p }

    static let chipColor = NSColor(name: nil) { PixelBalloon.chip(dark: $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua) }

    /// Carpetita roja de la ficha de acción
    static let folderIcon = NSImage(size: NSSize(width: 14, height: 11), flipped: false) { r in
        let red = NSColor(srgbRed: 0.80, green: 0.30, blue: 0.24, alpha: 1)
        red.setFill(); NSRect(x: 0, y: 0, width: 14, height: 9).fill(); NSRect(x: 0, y: 9, width: 6, height: 2).fill()
        red.blended(withFraction: 0.3, of: .black)?.setFill(); NSRect(x: 0, y: 7, width: 14, height: 1).fill()
        return true
    }

    var tailX: CGFloat = 40
    var separatorY: CGFloat = 0
    var thinking = false
    var cloudText: () -> String = { "" }

    override var isFlipped: Bool { false }

    func cloudLayout() -> (NSSize, NSAttributedString) {
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        var q = cloudText()
        if q.count > 90 { q = String(q.prefix(88)) + "…" }
        let a = NSAttributedString(string: q, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: ps])
        let r = a.boundingRect(with: NSSize(width: ChatBalloonView.width - 110, height: 200), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return (NSSize(width: ceil(r.width), height: ceil(r.height)), a)
    }

    func cloudHeight() -> CGFloat {
        let (t, _) = cloudLayout()
        return ((t.height + 96 + ChatBalloonView.tailSpace) / PixelBalloon.p).rounded(.up) * PixelBalloon.p
    }

    override func draw(_ dirty: NSRect) {
        NSColor.clear.set(); bounds.fill(using: .copy)
        let dark = PixelBalloon.isDark(self)
        let p = PixelBalloon.p
        NSGraphicsContext.current?.shouldAntialias = false
        PixelBalloon.draw(in: bounds, shape: thinking ? .cloud : .speech, tailX: tailX, dark: dark)
        if thinking {
            NSGraphicsContext.current?.shouldAntialias = true
            let (t, a) = cloudLayout()
            let bodyY = ChatBalloonView.tailSpace
            let mid = bodyY + (bounds.height - bodyY) / 2
            a.draw(with: NSRect(x: (bounds.width - (ChatBalloonView.width - 110)) / 2, y: mid - 2, width: ChatBalloonView.width - 110, height: t.height),
                   options: [.usesLineFragmentOrigin, .usesFontLeading])
            // tres puntitos: el que "piensa" va en naranjo y avanza
            NSGraphicsContext.current?.shouldAntialias = false
            let step = Int(CACurrentMediaTime() * 3) % 3
            for i in 0..<3 {
                let c = i == step ? orange : PixelBalloon.dim(dark: dark).withAlphaComponent(0.6)
                c.setFill()
                NSRect(x: (bounds.midX - 14 + CGFloat(i) * 10).rounded(), y: (mid - 16).rounded(), width: 3 * p, height: 3 * p).fill()
            }
            return
        }
        // línea punteada antes del campo de escribir
        PixelBalloon.border(dark: dark).setFill()
        var x = ChatBalloonView.margin
        while x < bounds.width - ChatBalloonView.margin {
            NSRect(x: x, y: separatorY, width: p, height: p).fill()
            x += 2 * p
        }
    }
}

/// Botón pixel: borde grueso con esquinas recortadas. El principal va en naranjo y lleva el verbo.
final class PixelButton: NSView {
    enum Style { case normal, primary, plain }
    let title: String
    let style: Style
    var onClick: (() -> Void)?
    private var pressed = false

    init(title: String, style: Style) {
        self.title = title; self.style = style
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    var font: NSFont { NSFont.systemFont(ofSize: style == .plain ? 15 : 12, weight: style == .primary ? .bold : .medium) }
    var preferredWidth: CGFloat {
        ceil((title as NSString).size(withAttributes: [.font: font]).width) + 34
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pressed = true; needsDisplay = true }
    override func mouseUp(with event: NSEvent) {
        pressed = false; needsDisplay = true
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func draw(_ dirty: NSRect) {
        let dark = PixelBalloon.isDark(self)
        let p = PixelBalloon.p
        if style != .plain {
            NSGraphicsContext.current?.shouldAntialias = false
            let r = bounds.insetBy(dx: 0, dy: 0)
            let border = PixelBalloon.border(dark: dark)
            border.setFill()
            NSRect(x: r.minX + p, y: r.minY, width: r.width - 2 * p, height: r.height).fill()
            NSRect(x: r.minX, y: r.minY + p, width: r.width, height: r.height - 2 * p).fill()
            var fill = style == .primary ? NSColor(srgbRed: 0.85, green: 0.38, blue: 0.29, alpha: 1) : PixelBalloon.fill(dark: dark)
            if pressed { fill = fill.blended(withFraction: 0.15, of: .black) ?? fill }
            fill.setFill()
            r.insetBy(dx: p, dy: p).fill()
        }
        NSGraphicsContext.current?.shouldAntialias = true
        let color: NSColor = style == .plain ? .secondaryLabelColor : (style == .primary ? ink : PixelBalloon.text(dark: dark))
        let a = NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: color])
        let s = a.size()
        a.draw(at: NSPoint(x: ((bounds.width - s.width) / 2).rounded(), y: ((bounds.height - s.height) / 2).rounded() + (pressed ? -1 : 0)))
    }
}
