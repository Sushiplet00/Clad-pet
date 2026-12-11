import Cocoa

// MARK: - Globo de texto: ventana aparte que crece con el texto (así nunca se corta)

final class BubbleView: NSView {
    var text = ""
    var color = ink
    static let font = NSFont.boldSystemFont(ofSize: 13)
    static let maxTextWidth: CGFloat = 230
    static var pad: CGFloat { U }                              // grosor del borde pixelado

    static func layout(_ s: String) -> (NSSize, NSAttributedString) {
        let ps = NSMutableParagraphStyle(); ps.alignment = .center; ps.lineBreakMode = .byWordWrapping
        let a = NSAttributedString(string: s, attributes: [.font: font, .paragraphStyle: ps])
        let r = a.boundingRect(with: NSSize(width: maxTextWidth, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return (NSSize(width: ceil(r.width), height: ceil(r.height)), a)
    }

    /// Tamaño total: texto + márgenes + borde, redondeado a la grilla de U, más la colita de abajo
    static func size(for s: String) -> NSSize {
        let (t, _) = layout(s)
        let w = ((t.width + 16) / U).rounded(.up) * U
        let h = ((t.height + 8) / U).rounded(.up) * U
        return NSSize(width: max(w, 6 * U), height: h + 2 * U)
    }

    override func draw(_ dirty: NSRect) {
        NSGraphicsContext.current?.shouldAntialias = false
        let tail = 2 * U
        let r = NSRect(x: 0, y: tail, width: bounds.width, height: bounds.height - tail)
        ink.setFill()
        NSRect(x: r.minX + U, y: r.minY, width: r.width - 2 * U, height: r.height).fill()
        NSRect(x: r.minX, y: r.minY + U, width: r.width, height: r.height - 2 * U).fill()
        // colita apuntando a Mini Claude
        let cx = ((bounds.midX - U) / U).rounded() * U
        NSRect(x: cx - U, y: U, width: 3 * U, height: U).fill()
        NSRect(x: cx, y: 0, width: U, height: U).fill()
        NSColor.white.setFill()
        r.insetBy(dx: U, dy: U).fill()
        NSRect(x: cx, y: U, width: U, height: U + 1).fill()
        NSGraphicsContext.current?.shouldAntialias = true
        let (ts, a) = BubbleView.layout(text)
        let m = NSMutableAttributedString(attributedString: a)
        m.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: m.length))
        m.draw(with: NSRect(x: (bounds.width - BubbleView.maxTextWidth) / 2, y: r.midY - ts.height / 2,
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
            view.color = s == "♥" ? orange : ink
            view.needsDisplay = true
        }
        var x = headTop.x - size.width / 2
        let y = headTop.y + 2
        if let a = (NSScreen.screens.first { $0.frame.contains(headTop) } ?? NSScreen.main)?.visibleFrame {
            x = min(max(x, a.minX + 4), a.maxX - size.width - 4)
        }
        win.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), display: s != shown)
        if shown == nil { win.orderFrontRegardless() }
        shown = s
    }
}
