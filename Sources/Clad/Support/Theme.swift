import Cocoa

// MARK: - Estilo del marco: pixel (el de siempre) o Glass (vidrio de macOS 26, "Liquid Glass")
//
// Solo cambia el marco: las burbujas del menú radial, sus abanicos y el globo del chat. El personaje, sus sprites y los
// globos chicos sobre su cabeza son pixel en los dos estilos (son Clad, no la interfaz). El color de Clad no se toca.
//
// El vidrio es el del sistema: NSGlassEffectView y NSGlassEffectContainerView (AppKit, macOS 26 o más nuevo).
// No hay imitación con blur a mano: antes de macOS 26 el estilo Glass aparece apagado y se queda el pixel.
// Esas clases solo existen en el SDK de macOS 26 (Swift 6.2, Xcode 26): con herramientas más viejas se compila sin Glass.

enum UITheme: String {
    case pixel, glass

    static var glassAvailable: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { return true }
        #endif
        return false
    }

    static var current: UITheme {
        get {
            let t = UITheme(rawValue: UserDefaults.standard.string(forKey: "temaClad") ?? "") ?? .pixel
            return t == .glass && !glassAvailable ? .pixel : t
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "temaClad") }
    }
    static var isGlass: Bool { current == .glass }

    /// Acento de la interfaz (#D85F4C): burbuja elegida, botón principal y tu ficha en el chat
    static let accent = NSColor(srgbRed: 0xD8 / 255.0, green: 0x5F / 255.0, blue: 0x4C / 255.0, alpha: 1)
}

/// Todo lo de macOS 26 pasa por aquí, para que el resto del código no se llene de `#available`
enum Glass {
    #if compiler(>=6.2)
    /// Vidrio del sistema. nil antes de macOS 26.
    static func make(cornerRadius: CGFloat) -> NSView? {
        guard #available(macOS 26, *) else { return nil }
        let g = NSGlassEffectView(frame: .zero)
        g.style = .regular
        g.cornerRadius = cornerRadius
        return g
    }

    /// Junta los vidrios de adentro cuando se tocan (y los dibuja en menos pasadas, según Apple)
    static func container(spacing: CGFloat) -> NSView? {
        guard #available(macOS 26, *) else { return nil }
        let c = NSGlassEffectContainerView(frame: .zero)
        c.spacing = spacing
        return c
    }

    static func setContent(_ glass: NSView, _ content: NSView) {
        if #available(macOS 26, *) {
            if let g = glass as? NSGlassEffectView { g.contentView = content }
            else if let c = glass as? NSGlassEffectContainerView { c.contentView = content }
        }
    }

    static func setCornerRadius(_ glass: NSView, _ r: CGFloat) {
        if #available(macOS 26, *), let g = glass as? NSGlassEffectView, g.cornerRadius != r { g.cornerRadius = r }
    }

    static func setTint(_ glass: NSView, _ color: NSColor?) {
        if #available(macOS 26, *), let g = glass as? NSGlassEffectView, g.tintColor != color { g.tintColor = color }
    }
    #else
    static func make(cornerRadius: CGFloat) -> NSView? { nil }
    static func container(spacing: CGFloat) -> NSView? { nil }
    static func setContent(_ glass: NSView, _ content: NSView) {}
    static func setCornerRadius(_ glass: NSView, _ r: CGFloat) {}
    static func setTint(_ glass: NSView, _ color: NSColor?) {}
    #endif
}

/// Vista que no recibe clics: lo que va encima del menú radial (vidrios y etiqueta) deja pasar el mouse al menú
class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
