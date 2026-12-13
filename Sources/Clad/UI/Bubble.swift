import Cocoa

// MARK: - Globo de texto: ventana aparte que crece con el texto (así nunca se corta)

final class BubbleView: NSView {
    var text = ""
    var color: NSColor?                                        // nil = el color de texto del globo
    static let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
    static let maxTextWidth: CGFloat = 220
    static let padX: CGFloat = 10, padY: CGFloat = 5

    static func layout(_ s: String) -> (NSSize, NSAttributedString) {
        let ps = NSMutableParagraphStyle(); ps.alignment = .center; ps.lineBreakMode = .byWordWrapping
        let a = NSAttributedString(string: s, attributes: [.font: font, .paragraphStyle: ps])
        let r = a.boundingRect(with: NSSize(width: maxTextWidth, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return (NSSize(width: ceil(r.width), height: ceil(r.height)), a)
    }

    /// Tamaño total: texto + márgenes + borde, en la grilla de PixelBalloon, más la cola y la sombra de abajo
    static func size(for s: String) -> NSSize {
        let p = PixelBalloon.p
        let (t, _) = layout(s)
        let w = ((t.width + 2 * padX + 2 * p) / p).rounded(.up) * p
        let h = ((t.height + 2 * padY + 2 * p) / p).rounded(.up) * p
        return NSSize(width: max(w, 16 * p), height: h + CGFloat(PixelBalloon.tailRows + 1) * p)
    }

    /// Dónde cae la cola (la cabeza de Clad), medido desde la izquierda del globo
    var tailX: CGFloat = 0

    override func draw(_ dirty: NSRect) {
        let dark = PixelBalloon.isDark(self)
        NSGraphicsContext.current?.shouldAntialias = false
        PixelBalloon.draw(in: bounds, shape: .speech, tailX: tailX, dark: dark)
        NSGraphicsContext.current?.shouldAntialias = true
        let bodyY = CGFloat(PixelBalloon.tailRows + 1) * PixelBalloon.p
        let (ts, a) = BubbleView.layout(text)
        let m = NSMutableAttributedString(attributedString: a)
        m.addAttribute(.foregroundColor, value: color ?? PixelBalloon.text(dark: dark), range: NSRange(location: 0, length: m.length))
        // "■ sin internet": el cuadradito va en rojo
        if text.hasPrefix("■") { m.addAttribute(.foregroundColor, value: NSColor(srgbRed: 0.85, green: 0.27, blue: 0.22, alpha: 1), range: NSRange(location: 0, length: 1)) }
        let midY = bodyY + (bounds.height - bodyY) / 2
        m.draw(with: NSRect(x: (bounds.width - BubbleView.maxTextWidth) / 2, y: (midY - ts.height / 2).rounded(),
                            width: BubbleView.maxTextWidth, height: ts.height),
               options: [.usesLineFragmentOrigin, .usesFontLeading])
    }
}

final class BubbleWindow {
    let win: NSWindow
    let view = BubbleView()
    var shown: String?

    init() {
        win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: .borderless, backing: .buffered, defer: true)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.level = .floating
        win.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        win.contentView = view
    }

    /// Lo pone centrado encima de la cabeza (sin salirse de la pantalla)
    func update(text: String?, headTop: CGPoint) {
        guard let s = text else {
            if shown != nil { win.orderOut(nil); shown = nil }
            return
        }
        let size = BubbleView.size(for: s)
        if s != shown {
            view.text = s
            view.color = s == "♥" ? orange : nil
            view.needsDisplay = true
        }
        // el globo queda un poco a la derecha de la cabeza y la cola baja hacia ella, como en la maqueta
        var x = headTop.x - size.width * 0.3
        let y = headTop.y + 2
        if let a = (NSScreen.screens.first { $0.frame.contains(headTop) } ?? NSScreen.main)?.visibleFrame {
            x = min(max(x, a.minX + 4), a.maxX - size.width - 4)
        }
        let tail = headTop.x - x.rounded()
        if abs(tail - view.tailX) > 0.5 { view.tailX = tail; view.needsDisplay = true }
        win.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), display: s != shown)
        if shown == nil { win.orderFrontRegardless() }
        shown = s
    }
}
