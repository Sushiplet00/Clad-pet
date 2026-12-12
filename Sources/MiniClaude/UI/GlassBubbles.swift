import Cocoa

// MARK: - Menú radial en estilo Glass: cada burbuja es un vidrio del sistema (NSGlassEffectView, macOS 26)
//
// Las posiciones, la animación, los clics y el teclado siguen siendo de RadialMenu: aquí solo se ponen los vidrios
// donde RadialMenu dice (placements) y se dibuja encima lo de adentro (RadialMenu.drawFace), igual que en pixel.
// Todo vive solo mientras el menú está abierto: al cerrarlo se quita de la ventana y no queda nada corriendo.

final class GlassBubbles {
    unowned let menu: RadialMenu
    let holder = PassThroughView()                    // no recibe clics: los clics siguen llegando a RadialMenu
    let container: NSView                             // NSGlassEffectContainerView: junta los vidrios que se tocan
    let content = PassThroughView()
    let overlay: LabelOverlay                         // la etiqueta del hover, encima de los vidrios
    var bubbles: [String: (glass: NSView, face: GlassFace)] = [:]

    init?(menu: RadialMenu) {
        guard let c = Glass.container(spacing: 0) else { return nil }   // 0: solo se juntan al salir, cuando se tocan
        self.menu = menu
        container = c
        overlay = LabelOverlay(menu: menu)
        holder.frame = menu.bounds
        holder.autoresizingMask = [.width, .height]
        container.frame = holder.bounds
        container.autoresizingMask = [.width, .height]
        content.frame = container.bounds
        content.autoresizingMask = [.width, .height]
        Glass.setContent(container, content)
        holder.addSubview(container)
        overlay.frame = menu.bounds
        overlay.autoresizingMask = [.width, .height]
        menu.addSubview(holder)
        menu.addSubview(overlay)
    }

    func remove() {
        holder.removeFromSuperview()
        overlay.removeFromSuperview()
        bubbles = [:]
    }

    /// Pone cada vidrio donde está su burbuja en este instante. Lo llama RadialMenu.redraw (animación, hover, abrir)
    func sync() {
        var seen = Set<String>()
        for d in menu.placements(CACurrentMediaTime()) {
            let n = menu.levels[d.l][d.i]
            let key = "\(d.l)-\(d.i)-\(n.born)"
            seen.insert(key)
            let b = bubbles[key] ?? make(n.item, r: n.r, key: key)
            guard let b else { continue }
            let size = (2 * n.r * max(d.scale, 0.01)).rounded()
            let f = NSRect(x: (d.pos.x - size / 2).rounded(), y: (d.pos.y - size / 2).rounded(), width: size, height: size)
            if b.glass.frame != f {
                b.glass.frame = f
                Glass.setCornerRadius(b.glass, size / 2)
                b.face.frame = NSRect(origin: .zero, size: f.size)
                b.face.needsDisplay = true
            }
            let selected = d.l < menu.path.count && menu.path[d.l] == d.i
            Glass.setTint(b.glass, selected ? UITheme.accent : nil)
            b.glass.alphaValue = d.alpha * (n.item.enabled ? 1 : 0.45)
            if b.face.selected != selected { b.face.selected = selected; b.face.needsDisplay = true }
        }
        for (k, b) in Array(bubbles) where !seen.contains(k) {
            b.glass.removeFromSuperview()
            bubbles[k] = nil
        }
    }

    private func make(_ item: RadialItem, r: CGFloat, key: String) -> (glass: NSView, face: GlassFace)? {
        guard let g = Glass.make(cornerRadius: r) else { return nil }
        let face = GlassFace(item: item, r: r)
        face.autoresizingMask = [.width, .height]
        Glass.setContent(g, face)
        content.addSubview(g)
        bubbles[key] = (g, face)
        return (g, face)
    }
}

/// Lo de adentro de una burbuja de vidrio: su SF Symbol (o el ícono pixel si no tiene), en el color de texto del sistema
final class GlassFace: PassThroughView {
    let item: RadialItem
    let r: CGFloat
    var selected = false

    init(item: RadialItem, r: CGFloat) {
        self.item = item; self.r = r
        super.init(frame: NSRect(x: 0, y: 0, width: 2 * r, height: 2 * r))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirty: NSRect) {
        guard bounds.width > 1 else { return }
        let tr = NSAffineTransform()
        tr.translateX(by: bounds.midX, yBy: bounds.midY)
        tr.scale(by: bounds.width / (2 * r))
        tr.concat()
        RadialMenu.drawFace(item, r: r, fg: selected ? .white : .labelColor, mark: UITheme.accent, selected: selected, glass: true)
    }
}

/// La etiqueta del hover (nombre y detalle) y las marcas de ventana, encima de los vidrios
final class LabelOverlay: PassThroughView {
    unowned let radial: RadialMenu   // no "menu": NSView ya tiene una propiedad con ese nombre
    init(menu: RadialMenu) { self.radial = menu; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirty: NSRect) {
        radial.drawBadges(radial.placements(CACurrentMediaTime()))   // marcas de "abre una ventana", sobre el vidrio
        if let l = radial.currentLabel() { radial.drawLabel(l) }
    }
}
