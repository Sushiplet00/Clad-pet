import Cocoa
import UniformTypeIdentifiers

// MARK: - Privacidad y memoria: qué guarda Clad en este Mac, qué sale de él y a quién
// Regla del proyecto: lo que Clad lee, observa o escucha no se guarda. Lo único guardado es lo que tú declaras
// (Sobre ti, reglas.txt) y los registros para deshacer. Esta ventana lo muestra todo y deja verlo y borrarlo.

enum Privacy {
    /// Variables para cada `claude` que abre Clad: sin métricas de uso, reportes de errores, encuestas ni /feedback.
    /// (code.claude.com/docs/en/data-usage: CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC apaga todo eso de una vez;
    /// las otras van por si una versión de Claude Code las separa.) Lo que pides igual va a Anthropic: sin eso no hay respuesta.
    static var claudeEnvironment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"] = "1"
        env["DISABLE_TELEMETRY"] = "1"
        env["DISABLE_ERROR_REPORTING"] = "1"
        env["DISABLE_FEEDBACK_COMMAND"] = "1"
        env["CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY"] = "1"
        // Una app abierta desde el Finder no recibe el PATH de la Terminal. Si Claude Code se instaló con npm,
        // `claude` es un script de Node y necesita encontrar `node`: va primero su propia carpeta (nvm, volta…)
        let mine = ClaudeFinder.path.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().deletingLastPathComponent().path }
        let extra = [mine, ClaudeFinder.path.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path },
                     "/opt/homebrew/bin", "/usr/local/bin"].compactMap { $0 }
        let path = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = (extra.filter { !path.split(separator: ":").contains(Substring($0)) } + [path]).joined(separator: ":")
        return env
    }

    /// Dónde decides si Anthropic entrena con tus conversaciones (30 días si no, hasta 5 años si sí)
    static let accountPrivacyURL = URL(string: "https://claude.ai/settings/data-privacy-controls")!

    /// Donde Claude Code dejó las conversaciones del chat de Clad antes de este cambio (una por cada vez que abriste el chat).
    /// Claude Code nombra la carpeta con la ruta en que corrió, cambiando todo lo que no es letra o número por "-".
    static var oldChatsDir: URL {
        let base = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        // Esas conversaciones son de cuando la app se llamaba MiniClaude: la carpeta lleva la ruta vieja, no supportDir
        let oldSupport = supportDir.deletingLastPathComponent().appendingPathComponent(Legacy.folder)
        let name = String(oldSupport.path.map { c -> Character in c.isASCII && (c.isLetter || c.isNumber) ? c : "-" })
        return base.appendingPathComponent("projects").appendingPathComponent(name)
    }

    static var oldChats: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: oldChatsDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jsonl" }
    }

    /// Borra solo los .jsonl de esa carpeta (y la carpeta si queda vacía). Devuelve cuántos no pudo borrar.
    static func eraseOldChats() -> Int {
        let fm = FileManager.default
        var failed = 0
        for u in oldChats where (try? fm.removeItem(at: u)) == nil { failed += 1 }
        if let left = try? fm.contentsOfDirectory(atPath: oldChatsDir.path), left.isEmpty { try? fm.removeItem(at: oldChatsDir) }
        return failed
    }

    /// Un archivo que Clad guarda en ~/Library/Application Support/Clad/
    struct Stored {
        let title: String
        let url: URL
        let what: String
        let eraseWarning: String?           // nil = no se borra desde aquí (lo escribes tú: se edita donde siempre)
        let erase: (() -> Void)?
    }

    static var stored: [Stored] {
        let fm = FileManager.default
        return [
            Stored(title: "Sobre ti", url: Profile.url,
                   what: "Lo que escribiste en Sobre ti: nombre, cómo quieres las respuestas, carpetas que usas seguido y dónde va cada tipo.",
                   eraseWarning: "Clad deja de saber tu nombre, tus carpetas y lo demás que le contaste.",
                   erase: { _ = Profile.erase() }),
            Stored(title: "Tus reglas para ordenar", url: Rules.url,
                   what: "Lo que escribiste en reglas.txt. Se edita en Ajustes → Archivos → Reglas y carpetas.",
                   eraseWarning: nil, erase: nil),
            Stored(title: "Lo último que hice", url: History.url,
                   what: "De dónde a dónde moví, pinté o mandé a la papelera cada archivo (rutas y nombres, nunca lo de adentro). Sirve para deshacer.",
                   eraseWarning: "Ya no vas a poder deshacer esas acciones, ni saber desde Clad de dónde venía lo que mandé a la tarjeta SD.",
                   erase: { _ = History.save([]) }),
            Stored(title: "Correos que ordené", url: MailOrganize.logURL,
                   what: "Para deshacer: cuenta, carpeta de origen y de destino, remitente y asunto de cada correo que moví.",
                   eraseWarning: "Ya no vas a poder deshacer los correos que moví (siguen donde están).",
                   erase: { _ = try? fm.removeItem(at: MailOrganize.logURL) }),
            Stored(title: "Canciones que te gustaron", url: Music.likesURL,
                   what: "Título y artista de cada canción que guardaste con «Me gusta esta». Solo las que tú elegiste; lo demás que suena no se anota.",
                   eraseWarning: "Pierdes la lista de canciones que te gustaron.",
                   erase: { _ = try? fm.removeItem(at: Music.likesURL) }),
            Stored(title: "Tus gustos musicales", url: MusicTaste.url,
                   what: "Lo que te gusta escuchar, en palabras: lo arma Clad desde tus me gusta cuando tocas Actualizar, y lo puedes editar. Sirve para elegir la radio.",
                   eraseWarning: "La radio vuelve a elegir al azar. Tus me gusta no se borran.",
                   erase: { MusicTaste.erase() }),
            Stored(title: "Eventos que agregué", url: Agenda.logURL,
                   what: "Para deshacer: título y hora de cada evento que agregué al Calendario.",
                   eraseWarning: "Ya no vas a poder deshacer esos eventos (siguen en tu Calendario).",
                   erase: { _ = try? fm.removeItem(at: Agenda.logURL) })]
    }

    static func size(of url: URL) -> String? {
        guard let n = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber else { return nil }
        return ByteCountFormatter.string(fromByteCount: n.int64Value, countStyle: .file)
    }
}

// MARK: - Ventana de Ajustes con barra lateral (regla del proyecto: la configuración va en ventana, no en el radial)
// Por ahora tiene una sección. Las demás (IA, Modelo, Apariencia, Sobre ti…) se mudan aquí después.

final class SettingsButton: NSButton {
    var handler: ((SettingsButton) -> Void)?
    @objc func fire() { handler?(self) }
    @discardableResult
    func on(_ h: @escaping (SettingsButton) -> Void) -> SettingsButton { handler = h; target = self; action = #selector(fire); return self }
}

final class SettingsPage: NSView { override var isFlipped: Bool { true } }

/// Fila que recibe archivos arrastrados desde el Finder (los ejemplos de una categoría)
final class SettingsDropRow: NSStackView {
    var onDrop: (([URL]) -> Void)?
    override init(frame: NSRect) {
        super.init(frame: frame)
        orientation = .horizontal; spacing = 6; alignment = .centerY
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    func urls(_ s: NSDraggingInfo) -> [URL] {
        (s.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [])
            .filter(Learned.isImage)
    }
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation {
        guard !urls(s).isEmpty else { return [] }
        wantsLayer = true; layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
        return .copy
    }
    override func draggingExited(_ s: NSDraggingInfo?) { layer?.backgroundColor = nil }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        layer?.backgroundColor = nil
        let u = urls(s)
        guard !u.isEmpty else { return false }
        DispatchQueue.main.async { [weak self] in self?.onDrop?(u) }     // la ventana se redibuja: después de soltar
        return true
    }
}

final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()

    /// La configuración vive acá, no en el radial (regla del proyecto: radial para acciones, ventana para ajustes)
    enum Section: String, CaseIterable {
        case general = "General"
        case appearance = "Apariencia"
        case ai = "IA"
        case files = "Archivos"
        case taught = "Lo que me enseñaste"
        case profile = "Sobre ti"
        case privacy = "Privacidad"
    }

    let panel: NSPanel
    let sidebar = NSStackView()
    let scroll = NSScrollView()
    var current: Section = .general
    weak var pet: Pet?
    /// Destinos de los controles de la página (NSControl no retiene su target); se vacía en cada render
    var boxes: [SettingsAction] = []
    /// Clad en vivo en Apariencia: se redibuja solo mientras esa página está a la vista
    var preview: LivePetView?
    var previewTimer: Timer?

    override init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 600),
                        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = "Ajustes de Clad"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 620, height: 420)
        super.init()
        panel.delegate = self
        build()
    }

    func build() {
        let side = NSVisualEffectView()
        side.material = .sidebar; side.blendingMode = .behindWindow; side.state = .followsWindowActiveState
        side.translatesAutoresizingMaskIntoConstraints = false
        sidebar.orientation = .vertical; sidebar.alignment = .leading; sidebar.spacing = 2
        sidebar.edgeInsets = NSEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        side.addSubview(sidebar)
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let content = panel.contentView!
        content.addSubview(side); content.addSubview(scroll)
        NSLayoutConstraint.activate([
            side.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            side.topAnchor.constraint(equalTo: content.topAnchor),
            side.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            side.widthAnchor.constraint(equalToConstant: 200),
            sidebar.leadingAnchor.constraint(equalTo: side.leadingAnchor),
            sidebar.trailingAnchor.constraint(equalTo: side.trailingAnchor),
            sidebar.topAnchor.constraint(equalTo: side.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: side.trailingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: content.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor)])
    }

    func show(pet: Pet, section: Section = .general) {
        self.pet = pet
        current = section
        render()
        if !panel.isVisible { panel.center() }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    // Al volver a la ventana (por ejemplo, después de borrar algo en el Finder) se vuelve a mirar el disco
    func windowDidBecomeKey(_ notification: Notification) { if panel.attachedSheet == nil { render() } }

    func render() {
        sidebar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for s in Section.allCases {
            let b = SettingsButton(title: s.rawValue, target: nil, action: nil).on { [weak self] _ in
                self?.current = s; self?.render()
            }
            b.bezelStyle = .recessed
            b.setButtonType(.pushOnPushOff)
            b.alignment = .left
            b.state = s == current ? .on : .off
            sidebar.addArrangedSubview(b)
            b.widthAnchor.constraint(equalTo: sidebar.widthAnchor, constant: -20).isActive = true
        }

        boxes = []
        previewTimer?.invalidate(); previewTimer = nil; preview = nil
        let views: [NSView]
        switch current {
        case .general: views = generalPage()
        case .appearance: views = appearancePage()
        case .ai: views = aiPage()
        case .files: views = filesPage()
        case .taught: views = taughtPage()
        case .profile: views = profilePage()
        case .privacy: views = privacyPage()
        }
        let stack = NSStackView(views: views)
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 22, bottom: 22, right: 22)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let doc = SettingsPage()
        doc.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(stack)
        let y = scroll.contentView.bounds.origin.y
        scroll.documentView = doc
        NSLayoutConstraint.activate([
            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            stack.topAnchor.constraint(equalTo: doc.topAnchor),
            stack.bottomAnchor.constraint(equalTo: doc.bottomAnchor)])
        for v in views { v.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -44).isActive = true }
        for (i, v) in views.enumerated() where i + 1 < views.count && (views[i + 1] as? NSTextField)?.font == headingFont {
            stack.setCustomSpacing(22, after: v)
        }
        doc.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: NSPoint(x: 0, y: y))     // no salta arriba al redibujar
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    // MARK: Piezas

    let headingFont = NSFont.boldSystemFont(ofSize: 13)

    func title(_ s: String) -> NSTextField {
        let t = NSTextField(labelWithString: s); t.font = .boldSystemFont(ofSize: 20); return t
    }
    func heading(_ s: String) -> NSTextField {
        let t = NSTextField(labelWithString: s); t.font = headingFont; return t
    }
    func para(_ s: String, small: Bool = false) -> NSTextField {
        let t = NSTextField(wrappingLabelWithString: s)
        t.font = .systemFont(ofSize: small ? 11 : 12.5)
        if small { t.textColor = .secondaryLabelColor }
        return t
    }
    func button(_ s: String, _ h: @escaping () -> Void) -> SettingsButton {
        let b = SettingsButton(title: s, target: nil, action: nil).on { _ in h() }
        b.bezelStyle = .rounded; b.controlSize = .small
        return b
    }
    func row(_ views: [NSView]) -> NSStackView {
        let s = NSStackView(views: views); s.orientation = .horizontal; s.spacing = 6; s.alignment = .firstBaseline
        return s
    }
    /// Una fila de archivo: título y descripción a la izquierda, botones a la derecha
    func fileRow(_ name: String, _ detail: String, buttons: [NSView]) -> NSView {
        let t = NSTextField(labelWithString: name); t.font = .systemFont(ofSize: 12.5, weight: .medium)
        let d = para(detail, small: true)
        let left = NSStackView(views: [t, d]); left.orientation = .vertical; left.alignment = .leading; left.spacing = 2
        left.setContentHuggingPriority(.defaultLow, for: .horizontal)
        left.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let right = NSStackView(views: buttons); right.orientation = .horizontal; right.spacing = 6
        right.setContentHuggingPriority(.required, for: .horizontal)
        right.setContentCompressionResistancePriority(.required, for: .horizontal)
        let s = NSStackView(views: [left, right]); s.orientation = .horizontal; s.alignment = .top; s.spacing = 12
        return s
    }

    func confirm(_ message: String, _ info: String, _ yes: String, _ go: @escaping () -> Void) {
        let a = NSAlert()
        a.messageText = message
        a.informativeText = info
        a.addButton(withTitle: yes).hasDestructiveAction = true
        a.addButton(withTitle: "Cancelar")
        a.beginSheetModal(for: panel) { [weak self] r in
            if r == .alertFirstButtonReturn { go() }
            self?.render()
        }
    }

    // MARK: Privacidad y memoria

    func privacyPage() -> [NSView] {
        var v: [NSView] = [title("Privacidad")]

        // 1. Qué recuerda
        v.append(heading("Qué recuerda Clad"))
        v.append(para("Entre una conversación y otra, nada. El chat recuerda lo que van hablando solo mientras está abierto, "
            + "en la memoria de Clad; al cerrarlo se olvida y no queda escrito en ningún lado. "
            + "Lo único que sabe de ti es lo que tú escribiste en Sobre ti y en tus reglas para ordenar, "
            + "y las categorías que le enseñaste con ejemplos (en \"Lo que me enseñaste\")."))

        // 2. Qué sale del Mac
        v.append(heading("Qué sale de tu Mac"))
        let now: String
        if !aiEnabled { now = "Ahora la IA está apagada: nada de lo que pides sale de tu Mac." }
        else if AI.isClaude {
            now = "Ahora usas Claude Code: lo que pides con IA va a Anthropic, la empresa de Claude, con tu cuenta. "
                + "Allá se guarda 30 días, o hasta 5 años si en tu cuenta permites que lo usen para entrenar."
        } else { now = "Ahora usas \(AI.provider.title): lo que pides con IA se procesa en este Mac y no sale de aquí." }
        v.append(para(now))
        if aiEnabled && AI.isClaude {
            v.append(row([button("Revisar si entrenan con tus datos (claude.ai)") { _ = NSWorkspace.shared.open(Privacy.accountPrivacyURL) }]))
        }
        v.append(para("Con Claude Code, esto es lo que le llega en cada caso:\n"
            + "• Chat: lo que escribes, lo que llevan hablando en esa ventana, tu nombre y Sobre ti.\n"
            + "• Corregir y redactar: el texto que copiaste.  • Resumir una página: el texto de la página.\n"
            + "• Organizar y sugerir papelera: solo los nombres de los archivos, nunca lo de adentro.\n"
            + "• Buscar por contenido: tu pregunta. Buscar en Notas: tu pregunta y hasta 8 notas recortadas.\n"
            + "• Resumen del día: títulos de eventos y recordatorios, remitente, asunto y un trozo de cada correo, y las notas modificadas.\n"
            + "• Ordenar correos: remitente, asunto y fecha.  • Agenda: tus eventos y recordatorios de la semana.\n"
            + "• Música: los nombres de tus playlists y la canción que suena (con la radio, para que Clad la comente), y tus gustos musicales con los nombres de las fuentes para elegir la radio.  • Dictado: el texto, si pides ordenarlo o resumirlo (el audio nunca).\n"
            + "• 💡 revisar: el párrafo que estabas escribiendo, solo si aceptas.\n"
            + "Nunca salen: el contenido de tus archivos, tus fotos (tampoco tus ejemplos: se comparan en este Mac), el audio, "
            + "tus carpetas frecuentes ni tus reglas.", small: true))
        v.append(para("Sin IA o con un modelo de este Mac, lo único que sale es: el nombre de tu ciudad y sus coordenadas a Open-Meteo "
            + "para el clima, y la página que pides resumir (Clad la descarga, así que ese sitio ve tu conexión).", small: true))
        v.append(para("Mediciones de uso, reportes de errores y encuestas de Claude Code: apagados siempre que Clad lo usa.", small: true))

        // 3. Lo que mira mientras trabajas
        v.append(heading("Lo que mira mientras trabajas"))
        v.append(para("Para reaccionar mira qué app está al frente, cuándo copias algo (no qué), si estás escribiendo y si llegan "
            + "archivos a Descargas. No ve tu pantalla. Nada de esto se guarda ni sale del Mac."))
        let read = SettingsButton(checkboxWithTitle: "Leer lo que escribo (Notas, TextEdit, Pages y Mail)", target: nil, action: nil)
            .on { b in
                WritingField.wanted = b.state == .on
                if WritingField.wanted && !AXIsProcessTrusted() { WritingField.askPermission() }
            }
        read.state = WritingField.wanted ? .on : .off
        read.isEnabled = WritingField.insideApp
        v.append(read)
        v.append(para(!WritingField.insideApp ? "Solo funciona como app instalada."
            : (WritingField.wanted && !AXIsProcessTrusted() ? "Falta el permiso de Accesibilidad en Ajustes del Sistema."
               : "Solo el párrafo donde está el cursor, nunca campos de contraseña. Sirve para ofrecerte revisarlo con la 💡."), small: true))

        // 4. Qué guarda en este Mac
        v.append(heading("Qué guarda en este Mac"))
        v.append(para("Todo es texto que puedes abrir y leer. Está en tu carpeta de Clad, no sale de aquí y borrarlo no toca tus archivos.", small: true))
        for f in Privacy.stored {
            let size = Privacy.size(of: f.url)
            var buttons: [NSView] = []
            if size != nil {
                buttons.append(button("Ver") { [weak self] in
                    if f.url == Profile.url, let p = self?.pet { p.openProfile() }
                    else { NSWorkspace.shared.activateFileViewerSelecting([f.url]) }
                })
                if let warn = f.eraseWarning, let erase = f.erase {
                    buttons.append(button("Borrar") { [weak self] in
                        self?.confirm("¿Borrar \(f.title.lowercased())?", warn, "Borrar") { erase() }
                    })
                }
            }
            v.append(fileRow(f.title + (size.map { " · " + $0 } ?? " · vacío"), f.what, buttons: buttons))
        }
        let cats = Learned.all
        v.append(fileRow("Lo que me enseñaste" + (cats.isEmpty ? " · nada" : " · \(cats.count) categoría(s)"),
                         "Una carpeta por categoría con copias chicas de tus ejemplos (JPEG de 512 px) y, si elegiste, la carpeta de destino en destino.txt.",
                         buttons: cats.isEmpty ? [] : [
            button("Ver") { _ = NSWorkspace.shared.open(Learned.dir) },
            button("Borrar") { [weak self] in
                self?.confirm("¿Olvidar las \(cats.count) categorías?", "Se borran tus ejemplos guardados en Clad (tus fotos originales no se tocan).", "Olvidar") {
                    _ = Learned.forgetAll()
                }
            }]))
        let old = Privacy.oldChats
        v.append(fileRow("Conversaciones viejas del chat" + (old.isEmpty ? " · ninguna" : " · \(old.count)"),
                         "Antes de este cambio, Claude Code guardaba cada conversación del chat en texto plano por 30 días "
                         + "(en ~/.claude/projects). Ya no se guardan; estas son las que quedaron.",
                         buttons: old.isEmpty ? [] : [
            button("Mostrar") { NSWorkspace.shared.activateFileViewerSelecting([Privacy.oldChatsDir]) },
            button("Borrar") { [weak self] in
                self?.confirm("¿Borrar \(old.count) conversaciones viejas?", "Se borran del disco. No afecta tu cuenta de Claude.", "Borrar") {
                    let failed = Privacy.eraseOldChats()
                    if failed > 0 { self?.pet?.say("No pude borrar \(failed)", 2) }
                }
            }]))
        v.append(fileRow("Preferencias", "Color, tamaño, IA elegida, ciudad del clima, carpetas vigiladas, interruptores. "
                         + "Las guarda macOS para Clad (local.clad).", buttons: []))
        v.append(row([button("Abrir la carpeta de Clad") { _ = NSWorkspace.shared.open(supportDir) }]))
        return v
    }

    // MARK: Lo que me enseñaste

    func taughtPage() -> [NSView] {
        var v: [NSView] = [title("Lo que me enseñaste")]
        v.append(para("Crea una categoría, dale unos ejemplos (arrástralos o elígelos) y dime a qué carpeta va. Para usarlo, elige "
            + "«Imágenes con lo que me enseñaste» en Archivos (aquí al lado) y después Archivos → Ordenar en el menú, o pídemelo en el chat: "
            + "«ordena las fotos con lo que te enseñé». Comparo cada imagen suelta con tus ejemplos y te muestro el plan. Nada se mueve sin tu sí y todo se puede deshacer."))
        v.append(para("Lo comparo con la visión de Apple, en este Mac: tus fotos no salen. Funciona bien con cosas que se ven bastante "
            + "distintas: capturas de pantalla, documentos y recibos, fotos de una pantalla, paisajes, comida. Con cosas parecidas entre sí "
            + "(dos personas, dos mascotas del mismo color) me voy a equivocar; lo que no se parece claramente a una sola categoría lo dejo "
            + "donde está. Mínimo \(Learned.minExamples) ejemplos; mejor 5 a 10 variados.", small: true))
        let cats = Learned.all
        if cats.isEmpty { v.append(para("Todavía no me enseñas nada.", small: true)) }
        for c in cats { v.append(categoryBox(c)) }
        v.append(row([button("Nueva categoría…") { [weak self] in self?.newCategory() }]))
        return v
    }

    func categoryBox(_ c: Learned.Category) -> NSView {
        let name = NSTextField(labelWithString: c.name); name.font = .systemFont(ofSize: 13, weight: .semibold)
        let goes = c.dest.map { "Va a " + ($0.path.replacingOccurrences(of: Watched.home.path, with: "~")) }
            ?? "Va a una carpeta «\(c.name)» dentro de la carpeta que ordenes"
        let count = c.examples.count < Learned.minExamples
            ? "\(c.examples.count) ejemplo(s): faltan \(Learned.minExamples - c.examples.count) para usarla"
            : "\(c.examples.count) ejemplos"
        let info = para(count + " · " + goes, small: true)

        let thumbs = SettingsDropRow()
        thumbs.onDrop = { [weak self] urls in self?.teach(urls, to: c) }
        for u in c.examples.prefix(10) {
            let iv = NSImageView(image: NSImage(contentsOf: u) ?? NSImage())
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.wantsLayer = true; iv.layer?.cornerRadius = 4; iv.layer?.masksToBounds = true
            iv.widthAnchor.constraint(equalToConstant: 52).isActive = true
            iv.heightAnchor.constraint(equalToConstant: 52).isActive = true
            iv.unregisterDraggedTypes()                    // que el arrastre lo reciba la fila, no la miniatura
            thumbs.addArrangedSubview(iv)
        }
        if c.examples.count > 10 { thumbs.addArrangedSubview(para("+\(c.examples.count - 10)", small: true)) }
        let hint = para(c.examples.isEmpty ? "Arrastra aquí fotos de ejemplo" : "Arrastra más aquí", small: true)
        thumbs.addArrangedSubview(hint)

        let buttons = row([
            button("Agregar ejemplos…") { [weak self] in self?.pickExamples(for: c) },
            button("Carpeta de destino…") { [weak self] in self?.pickDestination(for: c) },
            button("Ver ejemplos") { _ = NSWorkspace.shared.open(c.folder) },
            button("Olvidar") { [weak self] in
                self?.confirm("¿Olvidar «\(c.name)»?", "Se borran los ejemplos guardados en Clad. Tus fotos originales no se tocan.", "Olvidar") {
                    _ = Learned.forget(c)
                }
            }])
        let box = NSStackView(views: [name, info, thumbs, buttons])
        box.orientation = .vertical; box.alignment = .leading; box.spacing = 6
        box.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        box.wantsLayer = true
        box.layer?.cornerRadius = 8
        box.layer?.borderWidth = 1
        box.layer?.borderColor = NSColor.separatorColor.cgColor
        thumbs.heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true
        for x in [info, thumbs] { x.widthAnchor.constraint(equalTo: box.widthAnchor, constant: -24).isActive = true }
        return box
    }

    func newCategory() {
        let a = NSAlert()
        a.messageText = "Nueva categoría"
        a.informativeText = "Ponle el nombre que quieras. Si no eliges otra carpeta, ese nombre es también el de la carpeta adonde van."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = "Ej.: Recibos, Capturas, Pizarras"
        a.accessoryView = field
        a.addButton(withTitle: "Crear")
        a.addButton(withTitle: "Cancelar")
        a.window.initialFirstResponder = field
        a.beginSheetModal(for: panel) { [weak self] r in
            guard let self, r == .alertFirstButtonReturn else { return }
            switch Learned.create(field.stringValue) {
            case .success(let c): self.render(); self.pickExamples(for: c)
            case .failure(let e): self.pet?.say(e.message, 2.5); self.render()
            }
        }
    }

    func pickExamples(for c: Learned.Category) {
        let op = NSOpenPanel()
        op.allowsMultipleSelection = true
        op.canChooseDirectories = false
        op.allowedContentTypes = [.image]
        op.message = "Elige fotos de ejemplo para «\(c.name)» (mejor 5 a 10, variadas)"
        op.prompt = "Enseñar"
        op.beginSheetModal(for: panel) { [weak self] r in
            guard r == .OK else { return }
            self?.teach(op.urls, to: c)
        }
    }

    func teach(_ urls: [URL], to c: Learned.Category) {
        // Releer la categoría: puede haber cambiado desde que se dibujó la ventana
        let fresh = Learned.all.first { $0.name == c.name } ?? c
        let r = Learned.teach(urls, to: fresh)
        render()
        if !r.failed.isEmpty {
            let a = NSAlert()
            a.messageText = r.added > 0 ? "Guardé \(r.added) ejemplo(s); \(r.failed.count) no" : "No pude guardar esos ejemplos"
            a.informativeText = "Solo sirven imágenes que macOS pueda abrir:\n" + r.failed.prefix(8).joined(separator: "\n")
            a.beginSheetModal(for: panel, completionHandler: nil)
        } else if r.added > 0 {
            pet?.say("👀 aprendido", 1.5)
        }
    }

    func pickDestination(for c: Learned.Category) {
        let op = NSOpenPanel()
        op.canChooseDirectories = true
        op.canChooseFiles = false
        op.canCreateDirectories = true
        op.message = "¿A qué carpeta van las imágenes de «\(c.name)»? (Cancelar = una carpeta «\(c.name)» donde estén)"
        op.prompt = "Elegir"
        op.beginSheetModal(for: panel) { [weak self] r in
            Learned.setDestination(r == .OK ? op.url : nil, for: c)
            self?.render()
        }
    }

    func windowWillClose(_ notification: Notification) {
        previewTimer?.invalidate(); previewTimer = nil
        pet?.updateBubble()
    }
}
