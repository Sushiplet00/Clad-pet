import Cocoa
import ServiceManagement

// MARK: - Menú radial (clic derecho): burbujas que salen de Mini Claude, en vez de un NSMenu
// Las acciones son las mismas de siempre; solo cambia cómo se llega a ellas.
// Ojo: VoiceOver no lee estas burbujas (el NSMenu sí lo hacía).

/// Una burbuja del menú. Los íconos son pixel art escrito como texto: "#" tinta, "o" naranjo, "." vacío
struct RadialItem {
    var label: String
    var symbol: String? = nil               // ícono SF Symbol del estilo Glass (si no hay, usa el pixel o el texto)
    var opensWindow = false                 // abre una ventana aparte: lleva la marca de ventana en los dos estilos
    var icon: [String] = []
    var text: String? = nil                 // burbuja con texto en vez de ícono (ej. "500 MB")
    var enabled = true
    var note: String? = nil                 // segunda línea de la etiqueta: por qué está apagada o un detalle
    var on = false                          // interruptor encendido u opción elegida: punto naranjo
    var children: [RadialItem] = []
    var action: (() -> Void)? = nil
    var tint: NSColor? = nil                // color de los pixeles "o" del ícono (por defecto naranjo)
    var eyes: NSColor? = nil                // color de los pixeles "e" (ojos del Clad en miniatura)
}

/// Íconos de las burbujas, con el mismo lenguaje que el cuerpo: pixeles cuadrados, tinta y naranjo
enum RadialIcons {
    static let folder = [
        ".###.......",
        "#...######.",
        "###########",
        "#.........#",
        "#.........#",
        "#.........#",
        "#.........#",
        "###########"]
    static let pencil = [
        "........##.",
        ".......#..#",
        "......#..#.",
        ".....#..#..",
        "....#..#...",
        "...#..#....",
        "..#..#.....",
        ".#oo#......",
        ".#o#.......",
        ".##........"]
    static let search = [
        "..####.....",
        ".#....#....",
        "#......#...",
        "#......#...",
        "#......#...",
        "#......#...",
        ".#....#....",
        "..####o#...",
        ".......##..",
        "........##.",
        ".........##"]
    static let crayons = [
        "..#..#..#..",
        ".#o##o##o#.",
        ".#o##o##o#.",
        ".#o##o##o#.",
        ".#o##o##o#.",
        ".#o##o##o#.",
        ".#########."]
    static let web = [
        "###########",
        "##...#...#.",
        "#.#..#..#..",
        "#..#.#.#...",
        "#...###....",
        "#####o#....",
        "#...###....",
        "#..#.#.....",
        "#.#..#....."]
    static let parachute = [
        "..ooooooo..",
        ".oo###oo##.",
        "#.........#",
        ".#.......#.",
        "..#.....#..",
        "...#...#...",
        "....###....",
        "....###....",
        "....#.#...."]
    static let sun = [
        ".....#.....",
        ".#.......#.",
        "...#####...",
        "..#ooooo#..",
        "#.#ooooo#.#",
        "..#ooooo#..",
        "...#####...",
        ".#.......#.",
        ".....#....."]
    static let music = [
        "...#######.",
        "...#######.",
        "...#.....#.",
        "...#.....#.",
        "...#.....#.",
        ".###...###.",
        "####..####.",
        ".##....##.."]
    static let gear = [
        "....###....",
        ".#.#####.#.",
        "..#######..",
        ".###...###.",
        "####.o.####",
        ".###...###.",
        "..#######..",
        ".#.#####.#.",
        "....###...."]
    static let broom = [
        "........##.",
        ".......##..",
        "......##...",
        ".....##....",
        "...oooo....",
        "..######...",
        ".#.#.#.#...",
        "#.#.#.#....",
        "#.#.#.#...."]
    static let brush = [
        ".......###.",
        "......####.",
        ".....####..",
        "....o###...",
        "...ooo#....",
        "..ooo......",
        ".ooo.......",
        "oo........."]
    static let card = [
        "..######.",
        ".#......#",
        "#.o.o.o.#",
        "#.o.o.o.#",
        "#.......#",
        "#.......#",
        "#.......#",
        "#.......#",
        "#########"]
    static let sparkle = [
        "....#......",
        "...###.....",
        "....#...o..",
        ".......ooo.",
        "..#.....o..",
        ".###.......",
        "..#...#....",
        ".....###...",
        "......#...."]
    static let undo = [
        "..#........",
        ".##........",
        "#######....",
        ".##....#...",
        "..#.....#..",
        "........#..",
        "........#..",
        ".......#...",
        "..#####...."]
    static let chat = [
        ".#########.",
        "#.........#",
        "#.o..o..o.#",
        "#.........#",
        ".###.#####.",
        "...#.#.....",
        "...##......"]
    static let paper = [
        "##########.",
        "#........##",
        "#.oooo.#.##",
        "#......#.##",
        "#.####.#.##",
        "#........##",
        "#.######.##",
        "#........##",
        "##########."]
    static let chip = [
        "..#.#.#..",
        ".#######.",
        "##.....##",
        ".#.ooo.#.",
        "##.ooo.##",
        ".#.ooo.#.",
        "##.....##",
        ".#######.",
        "..#.#.#.."]
    static let ruler = [
        "###########",
        "#.#.#.#.#.#",
        "#.#...#...#",
        "#.........#",
        "###########"]
    static let trash = [
        "...###...",
        "#########",
        ".#.....#.",
        ".#.#.#.#.",
        ".#.#.#.#.",
        ".#.#.#.#.",
        ".#.....#.",
        "..#####.."]
    static let door = [
        "######...",
        "#....#...",
        "#....#...",
        "#..o.#.#.",
        "#....#.##",
        "#....####",
        "#....#.##",
        "#....#.#.",
        "######..."]
    static let mail = [
        "###########",
        "##.......##",
        "#.#.....#.#",
        "#..#...#..#",
        "#...#o#...#",
        "#....#....#",
        "#.........#",
        "###########"]
    static let calendar = [
        "###########",
        "#.#.....#.#",
        "###########",
        "#.........#",
        "#.o.#.#.#.#",
        "#.........#",
        "#.#.#.#.#.#",
        "###########"]
    static let calendarAdd = [
        "###########",
        "#.#.....#.#",
        "###########",
        "#....o....#",
        "#....o....#",
        "#..ooooo..#",
        "#....o....#",
        "###########"]
    static let mic = [
        "...###...",
        "..#ooo#..",
        "..#ooo#..",
        "..#ooo#..",
        "#.#ooo#.#",
        "#..###..#",
        ".#.....#.",
        "..#####..",
        "....#....",
        "..#####.."]
    static let eye = [
        "...........",
        "...#####...",
        ".##.....##.",
        "#...ooo...#",
        "#..ooooo..#",
        "#...ooo...#",
        ".##.....##.",
        "...#####...",
        "..........."]
    static let lock = [
        "....###....",
        "...#...#...",
        "...#...#...",
        "..#######..",
        "..#.....#..",
        "..#..o..#..",
        "..#..o..#..",
        "..#######.."]
    static let person = [
        "...###...",
        "..#####..",
        "..#####..",
        "...###...",
        ".........",
        ".#######.",
        "##ooooo##",
        "##ooooo##",
        "#########"]
    static let moon = [
        "..####...",
        ".##......",
        "##.......",
        "##.......",
        "##.......",
        "##.......",
        ".##......",
        "..####..."]
    static let headphones = [
        "..#######..",
        ".#.......#.",
        "#.........#",
        "#.........#",
        "##.......##",
        "#o#.....#o#",
        "#o#.....#o#",
        ".#.......#."]
    static let power = [
        ".....#.....",
        "..#..#..#..",
        ".#...#...#.",
        "#....#....#",
        "#.........#",
        "#.........#",
        ".#.......#.",
        "..#######.."]
}

/// Panel sin bordes que sí puede recibir teclas (para cerrar con Esc)
final class RadialPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Ventana transparente del tamaño de la pantalla, encima de todo, con las burbujas.
/// Las burbujas principales salen en un arco hacia arriba (Mini Claude vive pegado al borde de abajo).
/// Cada burbuja mantiene siempre su dirección: si no cabe (en una esquina o junto al Dock), el arco
/// entero se corre lo justo, en vez de girar o reordenarse. Así la mano aprende dónde está cada cosa.
final class RadialMenu: NSView {
    unowned let pet: Pet
    let panel: RadialPanel

    struct Node {
        var item: RadialItem
        var pos: CGPoint                    // dónde termina
        var from: CGPoint                   // de dónde sale (el centro o la burbuja madre)
        var r: CGFloat
        var born: CFTimeInterval
        var delay: Double
    }
    var levels: [[Node]] = []               // 0 = principales; 1, 2… = las que salen de la elegida
    var path: [Int] = []                    // qué burbuja está abierta en cada nivel
    var hub = CGPoint.zero                  // centro del arco principal
    var petHub = CGPoint.zero               // centro del cuerpo de Mini Claude
    var petRect = NSRect.zero
    var area = NSRect.zero                  // donde caben las burbujas (sin la barra de menús)
    var hover: (level: Int, index: Int)?
    var hoverPet = false
    var wiggle: (level: Int, index: Int, until: CFTimeInterval)?
    var anim: Timer?
    var lastDirty = NSRect.zero
    var previousApp: NSRunningApplication?  // a quién devolverle el foco al cerrar
    var glass: GlassBubbles?                // solo con el estilo Apple y mientras el menú está abierto
    let mainR: CGFloat = 23, subR: CGFloat = 20
    /// Cuánto tarda en salir cada burbuja (nada con "Reducir movimiento")
    var popTime: Double { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.001 : 0.22 }

    init(pet: Pet) {
        self.pet = pet
        panel = RadialPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: .borderless, backing: .buffered, defer: true)
        super.init(frame: .zero)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu                 // encima del Dock, igual que un menú normal
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = false         // recibe clics en toda la pantalla: un clic afuera lo cierra
        panel.contentView = self
        NotificationCenter.default.addObserver(self, selector: #selector(lostFocus), name: NSApplication.didResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(lostFocus), name: NSWindow.didResignKeyNotification, object: panel)
    }
    required init?(coder: NSCoder) { fatalError() }

    var isOpen: Bool { panel.isVisible }
    /// Te fuiste a otra app (⌘Tab, clic en el Dock): se cierra sin devolver el foco, ya lo tiene otra
    @objc func lostFocus() { close(restoreFocus: false) }

    func toggle() { if isOpen { close() } else { open() } }

    // MARK: Qué hay en cada burbuja (se arma de nuevo cada vez que se abre, con el estado del momento)

    /// Regla del proyecto (2026-12-12): el radial es solo para acciones de uno o dos clics. Seis burbujas, un solo nivel
    /// de abanico y como mucho 6 por abanico. La configuración vive en la ventana de Ajustes (SettingsWindow).
    func buildItems() -> [RadialItem] {
        let p = pet
        let busy = p.mood == .clean                   // mientras barre o pinta no se empieza otra tarea
        let busyNote: String? = busy ? "Espera que termine lo que estoy haciendo" : nil

        // Archivos: "Ordenar <carpeta>" usa el modo de Ajustes → Archivos (tus reglas siempre primero)
        let roots = Organize.roots
        let how = Organize.preferred
        let ruleCount = Rules.current.rules.count
        let orderNote = busyNote ?? (how.label + (ruleCount > 0 ? " · primero tus reglas" : "") + " · se cambia en Ajustes")
        var order: [RadialItem]
        if roots.isEmpty {
            order = [RadialItem(label: "Ordenar", symbol: "square.grid.2x2", opensWindow: true, icon: RadialIcons.broom,
                                note: "No vigilo ninguna carpeta: elígelas en Ajustes → Archivos", action: { p.openSettings(.files) })]
        } else if roots.count <= 2 {
            order = roots.map { r in
                RadialItem(label: "Ordenar " + r.name, symbol: "square.grid.2x2", icon: RadialIcons.broom, enabled: !busy, note: orderNote,
                           action: { p.orderFromMenu(r) })
            }
        } else {
            order = [RadialItem(label: "Ordenar…", symbol: "square.grid.2x2", opensWindow: true, icon: RadialIcons.broom, enabled: !busy,
                                note: busyNote ?? ("Elige cuál: " + Unused.rootNames), action: { p.orderAskFromMenu() })]
        }
        let files = RadialItem(label: "Archivos", symbol: "folder", icon: RadialIcons.folder, children: order + [
            RadialItem(label: "Colorear carpetas", symbol: "paintbrush", icon: RadialIcons.brush, enabled: !busy, note: busyNote, action: { p.paintFromMenu() }),
            RadialItem(label: "Sugerir papelera", symbol: "trash", opensWindow: true, icon: RadialIcons.trash, enabled: !busy,
                       note: busyNote ?? "Lo que no abres hace más de \(Unused.days) días", action: { p.unusedFromMenu() }),
            RadialItem(label: "Mandar pesados a la SD", symbol: "sdcard", icon: RadialIcons.card, enabled: !busy,
                       note: busyNote ?? "Más de \(Offload.human(Offload.threshold)) · el tamaño se cambia en Ajustes", action: { p.offloadFromMenu() }),
            RadialItem(label: "Limpiar caché", symbol: "sparkles", icon: RadialIcons.sparkle, enabled: !busy, note: busyNote, action: { p.cacheFromMenu() })])

        // Texto copiado ("Revisar lo que copié" sigue llegando con el 💡 mientras escribes)
        let write = RadialItem(label: "Texto", symbol: "pencil", icon: RadialIcons.pencil, note: "Lo que tengas copiado", children: [
            RadialItem(label: "Corregir", symbol: "text.badge.checkmark", icon: RadialIcons.pencil, note: "Ortografía y gramática; queda copiado al tiro",
                       action: { p.writeFromMenu("fix", title: "Corregir") }),
            RadialItem(label: "Más formal", text: "Ud.", action: { p.writeFromMenu("formal", title: "Más formal") }),
            RadialItem(label: "Más cercano", text: "hola", action: { p.writeFromMenu("casual", title: "Más cercano") }),
            RadialItem(label: "Más corto", text: "corto", action: { p.writeFromMenu("shorter", title: "Más corto") }),
            RadialItem(label: "Redactar algo nuevo", symbol: "square.and.pencil", icon: RadialIcons.paper, action: { p.writeFromMenu("draft", title: "Redactar") }),
            RadialItem(label: p.dictation.listening ? "Detener dictado" : "Dictar una nota", symbol: "mic", opensWindow: !p.dictation.listening, icon: RadialIcons.mic,
                       enabled: Dictation.possible && (!p.sleepMode || p.dictation.listening),
                       note: !Dictation.possible ? "Necesita la app instalada con permiso de micrófono"
                           : (p.dictation.listening ? "Lo que dijiste queda en la ventana" : "Se transcribe en este Mac; el audio no se guarda"),
                       on: p.dictation.listening, action: { p.dictation.toggle() })])

        // Buscar y preguntar
        let search = RadialItem(label: "Buscar y preguntar", symbol: "magnifyingglass", icon: RadialIcons.search, children: [
            RadialItem(label: "Preguntarle a Claude", symbol: "bubble.left", icon: RadialIcons.chat, note: "También: clic sobre Clad", action: { p.openChat() }),
            RadialItem(label: "Archivo por nombre", symbol: "magnifyingglass", icon: RadialIcons.search, action: { p.searchFromMenu() }),
            RadialItem(label: "Archivo por contenido", symbol: "doc.text.magnifyingglass", icon: RadialIcons.paper, note: "\"el PDF donde hablaba de…\"", action: { p.contentSearchFromMenu() }),
            RadialItem(label: "En Notas", symbol: "note.text", text: "Notas", action: { p.notesFromMenu() }),
            RadialItem(label: "Resumir la web copiada", symbol: "globe", text: "www", note: "Usa el link que tengas copiado", action: { p.webFromMenu() })])

        // Mi día (deshacer correos y calendario: en Clad → Lo último que hice; la ciudad del clima: en Ajustes → General)
        let weather: RadialItem
        if let city = Weather.city {
            weather = RadialItem(label: "Clima", symbol: "cloud.sun", icon: RadialIcons.sun,
                                 note: "\(city.name) · te aviso a las \(Weather.morningHour) y a las \(Weather.nightHour) h", action: { p.weatherClock.showNow() })
        } else {
            weather = RadialItem(label: "Clima", symbol: "cloud.sun", opensWindow: true, icon: RadialIcons.sun, note: "Elige tu ciudad · datos de Open-Meteo.com",
                                 action: { p.askCity(thenShow: true) })
        }
        let day = RadialItem(label: "Mi día", symbol: "sun.max", icon: RadialIcons.sun, children: [
            RadialItem(label: "Resumen del día", symbol: "sunrise", icon: RadialIcons.sun, note: "Calendario, recordatorios, correo y notas", action: { p.summaryFromMenu(days: 1) }),
            RadialItem(label: "Resumen de la semana", text: "7 d", action: { p.summaryFromMenu(days: 7) }),
            RadialItem(label: "Organizar la semana", symbol: "calendar", icon: RadialIcons.calendar, enabled: !busy,
                       note: busyNote ?? "Bloques en tus huecos libres; te muestro el plan antes", action: { p.weekFromMenu() }),
            RadialItem(label: "Añadir al calendario", symbol: "calendar.badge.plus", icon: RadialIcons.calendarAdd,
                       note: "\"dentista el jueves a las 4\"", action: { p.quickAddFromMenu() }),
            RadialItem(label: "Organizar correos", symbol: "envelope", icon: RadialIcons.mail, enabled: !busy,
                       note: busyNote ?? "Te muestro el plan antes de mover nada", action: { p.mailFromMenu() }),
            weather])

        // Música: los ánimos van directo en el abanico (antes en un tercer nivel). La app por defecto, en Ajustes → General.
        let moodSymbols = ["Concentrarme": "brain.head.profile", "Relajarme": "leaf", "Entrenar": "figure.run", "Una fiesta": "party.popper"]
        let moods = ["Concentrarme", "Relajarme", "Entrenar", "Una fiesta"].map { t in
            RadialItem(label: "Pon algo para " + t.lowercased(), symbol: moodSymbols[t], text: String(t.prefix(5)).lowercased(), action: { p.moodFromMenu(t) })
        }
        // Con la radio sonando: guardar la que te gusta, saltar a otra cosa y apagar (los ánimos cambiarían la radio por otra música)
        let radioItems: [RadialItem] = p.djMode ? [
            RadialItem(label: "Me gusta esta", symbol: "heart", text: "♥", note: "Se suma a tus gustos; se ve en Ajustes → Privacidad",
                       action: { p.likeFromMenu() }),
            RadialItem(label: "Otra cosa", symbol: "shuffle", text: "🎲", note: "Salta a algo distinto de lo tuyo", action: { p.otherFromMenu() }),
            RadialItem(label: "Apagar la radio", symbol: "radio", icon: RadialIcons.headphones, note: MusicRadio.current?.name,
                       on: true, action: { p.djFromMenu() })]
        : [RadialItem(label: "¿Qué suena?", symbol: "waveform", text: "♪?", action: { p.nowPlayingFromMenu() }),
           RadialItem(label: "Radio", symbol: "radio", icon: RadialIcons.headphones,
                      note: "\(MusicRadio.mix.label) · en \(MusicRadio.usesSpotify ? "Spotify" : "Música") (Ajustes → General)",
                      action: { p.djFromMenu() })] + moods
        let music = RadialItem(label: "Música", symbol: "music.note", icon: RadialIcons.music, note: "Con " + Music.preferred.label,
                               children: radioItems)

        // Clad: lo que es de él mismo. Ajustes abre la ventana; Lo último que hice es el único deshacer.
        let pending = History.pendingCount + (MailOrganize.canUndo ? 1 : 0) + (Agenda.canUndo ? 1 : 0)
        let clad = RadialItem(label: "Clad", icon: PetCharacter.current.miniIcon, children: [
            RadialItem(label: "Ajustes…", symbol: "gearshape", opensWindow: true, icon: RadialIcons.gear,
                       note: "Apariencia, IA, archivos, memoria y privacidad", action: { p.openSettings(.general) }),
            RadialItem(label: "Lo último que hice", symbol: "clock.arrow.circlepath", opensWindow: true, icon: RadialIcons.undo,
                       note: pending > 0 ? "Archivos, correos y calendario: \(pending) cosa(s) para deshacer" : "Todavía no he hecho nada que deshacer",
                       action: { p.historyFromMenu() }),
            RadialItem(label: ContextSense.quiet ? "No molestar: activado" : "No molestar", symbol: "moon", icon: RadialIcons.moon,
                       note: ContextSense.quiet ? "Clic para que vuelva a reaccionar a lo que haces" : "Solo hace lo suyo en su esquina",
                       on: ContextSense.quiet, action: {
                ContextSense.quiet.toggle()
                if ContextSense.quiet { p.sense.endOffer(accepted: false) }
                p.say(ContextSense.quiet ? "🤫" : "👋", 1.5)
            }),
            RadialItem(label: "Salir", symbol: "door.left.hand.open", icon: RadialIcons.door, action: { NSApp.terminate(nil) })],
            tint: PetLook.body, eyes: PetLook.eyes)

        // De izquierda a derecha
        return [files, write, search, day, music, clad]
    }

    // MARK: Abrir y cerrar

    func open() {
        let screen = NSScreen.screens.first { $0.frame.contains(pet.center) } ?? NSScreen.main!
        let f = screen.frame
        panel.setFrame(f, display: false)
        frame = NSRect(origin: .zero, size: f.size)
        let top = screen.visibleFrame.maxY - f.minY           // sin tapar la barra de menús
        area = NSRect(x: 8, y: 6, width: f.width - 16, height: top - 14)
        let c = CGPoint(x: pet.center.x - f.minX, y: pet.center.y - f.minY)
        petRect = NSRect(x: c.x - W / 2, y: c.y, width: W, height: 14 * U)
        petHub = CGPoint(x: c.x, y: c.y + 7 * U)
        path = []; hover = nil; hoverPet = false; wiggle = nil
        levels = [layoutMain(buildItems())]
        glass?.remove(); glass = nil
        if UITheme.isGlass { glass = GlassBubbles(menu: self) }
        pet.menuOpen = true                                     // se queda quieto mientras eliges
        pet.lastInteraction = CACurrentMediaTime()
        lastDirty = bounds
        needsDisplay = true
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        NSApp.activate(ignoringOtherApps: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(self)
        startAnim()
    }

    /// restoreFocus: devolverle el foco a la app en que estabas (si no se abrió una ventana mía)
    func close(restoreFocus: Bool = true) {
        guard panel.isVisible else { return }
        anim?.invalidate(); anim = nil
        panel.orderOut(nil)
        glass?.remove(); glass = nil                            // el vidrio no queda vivo con el menú cerrado
        pet.menuOpen = false
        levels = []; path = []; hover = nil; hoverPet = false
        let prev = previousApp; previousApp = nil
        guard restoreFocus, let prev else { return }
        DispatchQueue.main.async {                              // después de la acción: si abrió el chat o un aviso, se queda
            if NSApp.keyWindow == nil && NSApp.modalWindow == nil { prev.activate() }
        }
    }

    /// Esc o volver: cierra el último nivel abierto, y si no queda ninguno, el menú
    func back() {
        if path.isEmpty { close(); return }
        let old = contentRect()
        path.removeLast(); levels.removeLast()
        refreshHover(); redraw(old)
    }

    // MARK: Dónde va cada burbuja

    /// Las seis principales: arco de 150° hacia arriba. Si no cabe, se corre entero (misma forma, misma dirección)
    func layoutMain(_ items: [RadialItem]) -> [Node] {
        let n = items.count, r = mainR
        let span = CGFloat.pi * 150 / 180, start = CGFloat.pi * 165 / 180
        let step = n > 1 ? span / CGFloat(n - 1) : 0
        let R = n > 1 ? max(100, (2 * r + 8) / (2 * sin(step / 2))) : 0
        // Si lo arrastraste al borde de arriba y no caben hacia arriba, se abren hacia abajo (mismo orden)
        let up = petHub.y + R + r <= area.maxY
        let base = (0..<n).map { i -> CGPoint in
            let a = start - CGFloat(i) * step
            return CGPoint(x: R * cos(a), y: (up ? 1 : -1) * R * sin(a))
        }
        var shift = CGPoint.zero
        func placed() -> [CGPoint] { base.map { CGPoint(x: petHub.x + shift.x + $0.x, y: petHub.y + shift.y + $0.y) } }
        func fit() {
            let pts = placed()
            let minX = pts.map(\.x).min()! - r, maxX = pts.map(\.x).max()! + r
            let minY = pts.map(\.y).min()! - r, maxY = pts.map(\.y).max()! + r
            if minX < area.minX { shift.x += area.minX - minX } else if maxX > area.maxX { shift.x -= maxX - area.maxX }
            if minY < area.minY { shift.y += area.minY - minY } else if maxY > area.maxY { shift.y -= maxY - area.maxY }
        }
        fit()
        // En una esquina, al correrse de lado la burbuja de la punta puede quedar encima de él: entonces sube (o baja)
        let guardRect = petRect.insetBy(dx: -6, dy: -6)
        for _ in 0..<60 where placed().contains(where: { circle($0, r, hits: guardRect) }) {
            shift.y += up ? 4 : -4
        }
        fit()
        hub = CGPoint(x: petHub.x + shift.x, y: petHub.y + shift.y)
        let now = CACurrentMediaTime()
        return zip(items, placed()).enumerated().map { i, e in
            Node(item: e.0, pos: e.1, from: hub, r: r, born: now, delay: Double(i) * 0.03)
        }
    }

    /// Las que salen de una burbuja: un abanico hacia afuera. Si se sale de la pantalla o choca con otra
    /// burbuja (o con Mini Claude), prueba girarlo un poco y después abrirlo más lejos
    func fanOut(level l: Int, index i: Int) -> [Node] {
        let parent = levels[l][i]
        let items = parent.item.children
        let n = items.count
        let r = subR
        let origin = l == 0 ? hub : levels[l - 1][path[l - 1]].pos
        let dir = atan2(parent.pos.y - origin.y, parent.pos.x - origin.x)
        var obstacles = levels.prefix(l + 1).flatMap { $0 }.map { (p: $0.pos, r: $0.r) }
        obstacles.append((p: CGPoint(x: petRect.midX, y: petRect.midY), r: 30))
        if hypot(hub.x - petHub.x, hub.y - petHub.y) > 4 { obstacles.append((p: hub, r: 6)) }

        func points(_ R: CGFloat, _ off: CGFloat) -> [CGPoint] {
            // Separación fija entre burbujas (no un ángulo fijo): más lejos, el abanico se cierra y sigue compacto
            let minStep = 2 * asin(min(1, (2 * r + 6) / (2 * R)))
            let comfy = 2 * asin(min(1, (2 * r + 12) / (2 * R)))
            let step = n > 1 ? max(min(CGFloat.pi / 4, comfy), minStep) : 0
            let first = dir + off + step * CGFloat(n - 1) / 2       // de izquierda a derecha mirando hacia afuera
            return (0..<n).map { k in
                let a = first - CGFloat(k) * step
                return CGPoint(x: parent.pos.x + R * cos(a), y: parent.pos.y + R * sin(a))
            }
        }
        func ok(_ pts: [CGPoint]) -> Bool {
            pts.allSatisfy { q in
                q.x - r >= area.minX && q.x + r <= area.maxX && q.y - r >= area.minY && q.y + r <= area.maxY &&
                obstacles.allSatisfy { hypot(q.x - $0.p.x, q.y - $0.p.y) >= r + $0.r + 4 }
            }
        }
        var chosen: [CGPoint]?
        // Los abanicos de 6-7 burbujas (Archivos, tamaños de la SD) no caben cerca en una esquina: se prueba más lejos
        search: for R: CGFloat in [76, 96, 118, 140, 165, 190, 220, 250, 285] {
            for deg in stride(from: 0, through: 180, by: 15) {
                let signs: [CGFloat] = deg == 0 ? [1] : [1, -1]
                for sign in signs {
                    let pts = points(R, sign * CGFloat(deg) * .pi / 180)
                    if ok(pts) { chosen = pts; break search }
                }
            }
        }
        // Último recurso: el abanico de siempre, metido a la fuerza dentro de la pantalla
        let pts = chosen ?? points(96, 0).map {
            CGPoint(x: min(max($0.x, area.minX + r), area.maxX - r), y: min(max($0.y, area.minY + r), area.maxY - r))
        }
        let now = CACurrentMediaTime()
        return zip(items, pts).enumerated().map { k, e in
            Node(item: e.0, pos: e.1, from: parent.pos, r: r, born: now, delay: Double(k) * 0.03)
        }
    }

    func circle(_ c: CGPoint, _ r: CGFloat, hits rect: NSRect) -> Bool {
        let dx = c.x - min(max(c.x, rect.minX), rect.maxX), dy = c.y - min(max(c.y, rect.minY), rect.maxY)
        return dx * dx + dy * dy < r * r
    }

    // MARK: Animación (solo corre mientras salen las burbujas o una tiembla; después no gasta nada)

    func progress(_ n: Node, _ now: CFTimeInterval) -> CGFloat {
        CGFloat(min(max((now - n.born - n.delay) / popTime, 0), 1))
    }

    func startAnim() {
        guard anim == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.animStep() }
        RunLoop.main.add(t, forMode: .common)
        anim = t
    }

    func animStep() {
        let now = CACurrentMediaTime()
        redraw(lastDirty)
        let popping = levels.joined().contains { progress($0, now) < 1 }
        let shaking = (wiggle?.until ?? 0) > now
        if !popping && !shaking { anim?.invalidate(); anim = nil; wiggle = nil; redraw(lastDirty) }
    }

    /// Solo redibuja la zona de las burbujas y la etiqueta (la ventana es del tamaño de la pantalla)
    func contentRect() -> NSRect {
        var r = petRect.union(NSRect(x: hub.x, y: hub.y, width: 1, height: 1))
        for n in levels.joined() {
            r = r.union(NSRect(x: n.pos.x - n.r, y: n.pos.y - n.r, width: 2 * n.r, height: 2 * n.r))
        }
        r = r.insetBy(dx: -20, dy: -20)
        if let box = currentLabel()?.box { r = r.union(box.insetBy(dx: -4, dy: -4)) }
        return r.intersection(bounds)
    }

    func redraw(_ old: NSRect) {
        let now = contentRect()
        setNeedsDisplay(old.union(now))
        glass?.sync()
        glass?.overlay.setNeedsDisplay(old.union(now))
        lastDirty = now
    }

    // MARK: Dibujo

    func easeOutBack(_ t: CGFloat) -> CGFloat {
        let c1: CGFloat = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
    }

    /// Dónde está cada burbuja en este instante (con la animación de salida, el temblor y el hover)
    struct Placed { let l: Int; let i: Int; let pos: CGPoint; let scale: CGFloat; let alpha: CGFloat; let gapFrom: CGFloat }

    func placements(_ now: CFTimeInterval) -> [Placed] {
        var out: [Placed] = []
        let shifted = hypot(hub.x - petHub.x, hub.y - petHub.y) > 4
        for (l, lv) in levels.enumerated() {
            for (i, n) in lv.enumerated() {
                let p = progress(n, now)
                guard p > 0 else { continue }
                let e = 1 - pow(1 - p, 3)
                var pos = CGPoint(x: n.from.x + (n.pos.x - n.from.x) * e, y: n.from.y + (n.pos.y - n.from.y) * e)
                if let w = wiggle, w.level == l, w.index == i, w.until > now {
                    pos.x += CGFloat(sin((w.until - now) * 70)) * 3
                }
                var alpha = min(1, p * 2)
                if l < path.count && i != path[l] { alpha *= 0.45 }      // las hermanas de la abierta se apagan
                let gapFrom: CGFloat = l == 0 ? (shifted ? 4 : 26) : levels[l - 1][path[l - 1]].r + 3
                let hovered = hover.map { $0.level == l && $0.index == i } ?? false
                out.append(Placed(l: l, i: i, pos: pos, scale: easeOutBack(p) * (hovered && n.item.enabled ? 1.1 : 1),
                                  alpha: alpha, gapFrom: gapFrom))
            }
        }
        return out
    }

    override func draw(_ dirty: NSRect) {
        // Casi transparente (no del todo): así los clics fuera de las burbujas llegan aquí y cierran el menú
        NSColor(white: 0, alpha: 0.01).setFill()
        dirty.fill(using: .copy)
        guard !levels.isEmpty else { return }
        let now = CACurrentMediaTime()

        // Si el arco se tuvo que correr, un camino de puntos lo une con Mini Claude
        if hypot(hub.x - petHub.x, hub.y - petHub.y) > 4 {
            dots(from: petHub, to: hub, startGap: 26, endGap: 0)
            dotColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: hub.x - 3, y: hub.y - 3, width: 6, height: 6)).fill()
        }
        let drawn = placements(now)
        for d in drawn {
            let n = levels[d.l][d.i]
            dots(from: n.from, to: d.pos, startGap: d.gapFrom, endGap: n.r + 3, alpha: d.alpha * (n.item.enabled ? 1 : 0.6))
        }
        // Estilo Apple: las burbujas son vidrios (GlassBubbles) y la etiqueta va encima de ellos (labelOverlay)
        guard glass == nil else { return }
        for d in drawn { bubble(levels[d.l][d.i], at: d.pos, scale: d.scale, alpha: d.alpha, selected: d.l < path.count && path[d.l] == d.i) }
        drawBadges(drawn)

        if let l = currentLabel() { drawLabel(l) }
    }

    /// Las marcas de "abre una ventana" de las burbujas visibles (en Glass las dibuja LabelOverlay, encima de los vidrios)
    func drawBadges(_ drawn: [Placed]) {
        for d in drawn {
            let n = levels[d.l][d.i]
            guard n.item.opensWindow else { continue }
            RadialMenu.drawWindowBadge(at: d.pos, r: n.r, scale: d.scale, alpha: d.alpha * (n.item.enabled ? 1 : 0.45), glass: glass != nil)
        }
    }

    var dotColor: NSColor { glass == nil ? orange : UITheme.accent }

    /// Camino de puntos naranjos (se ve sobre fondos claros y oscuros)
    func dots(from a: CGPoint, to b: CGPoint, startGap: CGFloat, endGap: CGFloat, alpha: CGFloat = 1) {
        let d = hypot(b.x - a.x, b.y - a.y)
        guard d > startGap + endGap + 4 else { return }
        let ux = (b.x - a.x) / d, uy = (b.y - a.y) / d
        let round = glass != nil
        dotColor.withAlphaComponent(alpha * (round ? 0.6 : 0.9)).setFill()
        var s = startGap + 3
        while s < d - endGap - 2 {
            let x = (a.x + ux * s).rounded(), y = (a.y + uy * s).rounded()
            if round { NSBezierPath(ovalIn: NSRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)).fill() }
            else { NSRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3).fill() }      // puntos cuadrados, como pixeles
            s += 8
        }
    }

    func bubble(_ n: Node, at c: CGPoint, scale: CGFloat, alpha: CGFloat, selected: Bool) {
        guard let ctx = NSGraphicsContext.current else { return }
        ctx.saveGraphicsState()
        ctx.cgContext.setAlpha(alpha * (n.item.enabled ? 1 : 0.45))
        let tr = NSAffineTransform()
        tr.translateX(by: c.x, yBy: c.y)
        tr.scale(by: max(scale, 0.01))
        tr.concat()
        let r = n.r
        // La burbuja es lisa (como la pill de la barra de menús), el ícono es pixel art
        ctx.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 0, alpha: 0.28)
        sh.shadowBlurRadius = 6
        sh.shadowOffset = NSSize(width: 0, height: -1.5)
        sh.set()
        (selected ? ink : NSColor.white).setFill()
        NSBezierPath(ovalIn: NSRect(x: -r, y: -r, width: 2 * r, height: 2 * r)).fill()
        ctx.restoreGraphicsState()
        RadialMenu.drawFace(n.item, r: r, fg: selected ? NSColor.white : ink, mark: orange, selected: selected)
        ctx.restoreGraphicsState()
    }

    /// Lo de adentro de una burbuja, centrado en (0, 0): ícono pixel o texto, el punto de "elegido" y los tres pixeles
    /// de "tiene más adentro". Lo usan el estilo pixel (dibujado aquí) y el Apple (dibujado sobre el vidrio).
    static func drawFace(_ item: RadialItem, r: CGFloat, fg: NSColor, mark: NSColor, selected: Bool, glass: Bool = false) {
        guard let ctx = NSGraphicsContext.current else { return }
        if glass, let name = item.symbol, let img = symbolImage(name, size: r * 0.74) {
            // Estilo Glass: SF Symbol en el color del texto. Se pinta como máscara para que tome `fg` tal cual.
            let s = img.size
            let rect = NSRect(x: (-s.width / 2).rounded(), y: (-s.height / 2).rounded(), width: s.width, height: s.height)
            ctx.cgContext.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
            img.draw(in: rect)
            fg.setFill()
            rect.fill(using: .sourceAtop)
            ctx.cgContext.endTransparencyLayer()
        } else if let text = item.text {
            let font = NSFont.systemFont(ofSize: text.count > 4 ? 9 : 10, weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg]
            let s = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: NSPoint(x: -s.width / 2, y: -s.height / 2), withAttributes: attrs)
        } else {
            ctx.shouldAntialias = false
            let rows = item.icon
            let w = CGFloat(rows.map(\.count).max() ?? 0), h = CGFloat(rows.count)
            let cell: CGFloat = min(2, 30 / max(w, h, 1))     // un personaje con más detalle se achica para caber
            let ox = (-w * cell / 2).rounded(), oy = (h * cell / 2).rounded()
            for (j, row) in rows.enumerated() {
                for (k, ch) in row.enumerated() {
                    switch ch {
                    case "#": fg.setFill()
                    case "o": (item.tint ?? orange).setFill()
                    case "e": (item.eyes ?? fg).setFill()
                    default: continue
                    }
                    NSRect(x: ox + CGFloat(k) * cell, y: oy - CGFloat(j + 1) * cell, width: cell, height: cell).fill()
                }
            }
            ctx.shouldAntialias = true
        }
        if item.on {                                     // encendido / elegido
            mark.setFill()
            NSBezierPath(ovalIn: NSRect(x: r * 0.55, y: r * 0.55, width: 8, height: 8)).fill()
        }
        if !item.children.isEmpty && !selected {          // tiene más adentro: tres pixeles abajo
            fg.withAlphaComponent(0.5).setFill()
            for k in 0..<3 { NSRect(x: -5 + CGFloat(k) * 4, y: -r + 4, width: 2, height: 2).fill() }
        }
    }

    /// SF Symbol a ese tamaño (en caché: se pide en cada cuadro de la animación). nil si el nombre no existe en este macOS.
    private static var symbolCache: [String: NSImage] = [:]
    static func symbolImage(_ name: String, size: CGFloat) -> NSImage? {
        let key = "\(name)@\(Int(size * 2))"
        if let img = symbolCache[key] { return img }
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil),
              let img = base.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: .medium)) else { return nil }
        symbolCache[key] = img
        return img
    }

    /// Marca de "abre una ventana": un cuadrito en el borde de abajo a la derecha de la burbuja, con una ventana adentro.
    /// Va en los dos estilos (pixel: cuadrado tinta con ventana pixel; Glass: círculo del acento con el símbolo macwindow).
    static func drawWindowBadge(at c: CGPoint, r: CGFloat, scale: CGFloat, alpha: CGFloat, glass: Bool) {
        guard let ctx = NSGraphicsContext.current, scale > 0.3 else { return }
        ctx.saveGraphicsState()
        ctx.cgContext.setAlpha(alpha)
        let k = r * scale * 0.72                       // sobre el borde, a 45°
        let bc = CGPoint(x: (c.x + k).rounded(), y: (c.y - k).rounded())
        if glass {
            let br: CGFloat = 8
            UITheme.accent.setFill()
            NSBezierPath(ovalIn: NSRect(x: bc.x - br, y: bc.y - br, width: 2 * br, height: 2 * br)).fill()
            if let img = symbolImage("macwindow", size: 8.5) {
                let s = img.size
                let rect = NSRect(x: (bc.x - s.width / 2).rounded(), y: (bc.y - s.height / 2).rounded(), width: s.width, height: s.height)
                ctx.cgContext.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
                img.draw(in: rect)
                NSColor.white.setFill()
                rect.fill(using: .sourceAtop)
                ctx.cgContext.endTransparencyLayer()
            }
        } else {
            ctx.shouldAntialias = false
            let box = NSRect(x: bc.x - 7, y: bc.y - 6, width: 14, height: 12)
            NSColor.white.setFill(); box.insetBy(dx: -1, dy: -1).fill()      // borde blanco: se separa de la burbuja
            ink.setFill(); box.fill()
            // ventana pixel 4×3 de 2 pt: barra de título llena y marco
            NSColor.white.setFill()
            let o = NSPoint(x: box.minX + 3, y: box.minY + 3)
            NSRect(x: o.x, y: o.y + 4, width: 8, height: 2).fill()
            NSRect(x: o.x, y: o.y, width: 2, height: 4).fill()
            NSRect(x: o.x + 6, y: o.y, width: 2, height: 4).fill()
            NSRect(x: o.x, y: o.y, width: 8, height: 2).fill()
            ctx.shouldAntialias = true
        }
        ctx.restoreGraphicsState()
    }

    /// Etiqueta ya ubicada: el nombre de la burbuja y una segunda línea con el detalle
    struct Label { let title: NSAttributedString; let note: NSAttributedString?; let box: NSRect }

    /// La etiqueta del hover actual. Se calcula ANTES de dibujar para que la zona que se redibuja la incluya
    /// entera (si no, al pasar de una burbuja a otra la etiqueta nueva salía cortada).
    func currentLabel() -> Label? {
        if let h = hover, h.level < levels.count, h.index < levels[h.level].count {
            let n = levels[h.level][h.index]
            return layoutLabel(n.item.label, n.item.note, near: n.pos, r: n.r)
        }
        if hoverPet { return layoutLabel("Hablar con Clad", nil, near: CGPoint(x: petRect.midX, y: petRect.midY), r: petRect.height / 2) }
        return nil
    }

    func layoutLabel(_ title: String, _ note: String?, near p: CGPoint, r: CGFloat) -> Label {
        let t = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white])
        let nt = note.map { NSAttributedString(string: $0, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor(white: 0.8, alpha: 1)]) }
        let ts = t.size(), ns = nt?.size() ?? .zero
        let w = ceil(max(ts.width, ns.width)) + 18, h = ceil(ts.height + (nt == nil ? 0 : ns.height + 1)) + 10
        var x = p.x - w / 2
        var y = p.y + r + 8
        if y + h > area.maxY { y = p.y - r - 8 - h }
        x = min(max(x, area.minX), area.maxX - w)
        return Label(title: t, note: nt, box: NSRect(x: x.rounded(), y: y.rounded(), width: w, height: h))
    }

    func drawLabel(_ l: Label) {
        ink.withAlphaComponent(0.92).setFill()
        NSBezierPath(roundedRect: l.box, xRadius: 7, yRadius: 7).fill()
        l.title.draw(at: NSPoint(x: l.box.minX + 9, y: l.box.maxY - 5 - l.title.size().height))
        l.note?.draw(at: NSPoint(x: l.box.minX + 9, y: l.box.minY + 5))
    }

    // MARK: Mouse y teclado

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
        super.updateTrackingAreas()
    }

    /// La burbuja bajo el punto (las del último nivel primero, porque quedan encima)
    func hit(_ p: CGPoint) -> (level: Int, index: Int)? {
        let now = CACurrentMediaTime()
        for l in levels.indices.reversed() {
            for (i, n) in levels[l].enumerated() where progress(n, now) > 0.5 {
                if hypot(p.x - n.pos.x, p.y - n.pos.y) <= n.r + 2 { return (l, i) }
            }
        }
        return nil
    }

    func refreshHover() {
        guard let w = window else { return }
        let p = convert(w.mouseLocationOutsideOfEventStream, from: nil)
        hover = hit(p)
        hoverPet = hover == nil && petRect.contains(p)
    }

    override func mouseMoved(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        let h = hit(p)
        let hp = h == nil && petRect.contains(p)
        let same = (h == nil && hover == nil) || (h != nil && hover != nil && h!.level == hover!.level && h!.index == hover!.index)
        if !same || hp != hoverPet {
            hover = h; hoverPet = hp
            redraw(lastDirty)
        }
    }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if let h = hit(p) { activate(h.level, h.index); return }
        if petRect.contains(p) { close(); pet.openChat(); return }     // clic sobre él: abre el chat
        close()                                                          // clic afuera: cierra, como un menú
    }

    override func rightMouseDown(with e: NSEvent) { close() }

    override func keyDown(with e: NSEvent) {
        if e.keyCode == 53 { back() } else { super.keyDown(with: e) }   // Esc
    }

    func activate(_ l: Int, _ i: Int) {
        let item = levels[l][i].item
        guard item.enabled else {                         // apagada: tiembla (el porqué está en la etiqueta)
            wiggle = (l, i, CACurrentMediaTime() + 0.3)
            hover = (l, i)
            startAnim()
            return
        }
        if item.children.isEmpty {
            close()
            item.action?()
            return
        }
        let old = contentRect()
        if path.count > l && path[l] == i {               // ya estaba abierta: la cierra
            path = Array(path.prefix(l))
            levels = Array(levels.prefix(l + 1))
        } else {
            path = Array(path.prefix(l)) + [i]
            levels = Array(levels.prefix(l + 1))
            levels.append(fanOut(level: l, index: i))
            startAnim()
        }
        refreshHover()
        redraw(old)
    }
}
