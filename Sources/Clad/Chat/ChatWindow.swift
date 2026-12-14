import Cocoa

// MARK: - Chat con Claude Haiku (usa el comando `claude` con tu sesión de Claude Code)

final class ChatWindow: NSObject, NSWindowDelegate, NSTextViewDelegate {
    unowned let pet: Pet
    let panel: ChatPanel
    let textView: NSTextView
    let input: NSTextField
    /// La conversación vive solo aquí, en memoria: al cerrar el chat se olvida. Antes se usaba una sesión de
    /// Claude Code (--session-id/--resume), que deja la conversación escrita en ~/.claude/projects/ por 30 días.
    var turns: [(q: String, a: String)] = []
    var lastQuestion = ""
    var pendingOffload: Offload.Plan? { didSet { refreshActions() } }
    var pendingCache: [CacheClean.Entry]? { didSet { refreshActions() } }
    var pendingOrganize: Organize.Plan? { didSet { refreshActions() } }
    var pendingMail: MailOrganize.Plan? { didSet { refreshActions() } }
    var pendingAgenda: Agenda.Plan? { didSet { refreshActions() } }
    var pendingConfirm: (yes: () -> Void, cancel: String)? { didSet { refreshActions() } }   // una pregunta de sí o no (ver confirm)

    let systemBase = """
    Eres Clad, una pequeña mascota que vive en el escritorio del usuario. \
    Responde preguntas rápidas de forma breve, clara y amable, en el idioma del usuario. \
    Usa texto plano, sin tablas ni markdown pesado.
    """
    /// Lo que contaste en "Sobre ti" va solo aquí, en el chat (ver Profile.promptLine)
    var systemPrompt: String { systemBase + Profile.promptLine() }
    var aiOn: Bool { aiEnabled && AI.ready }
    var offeredFallback = false               // ya ofreció pasar a una IA gratis (una vez por apertura del chat)

    /// "Clad · Haiku · medio", "Clad · Modelo de Apple"… o "sin IA"
    func updateTitle() { modelLabel.stringValue = aiOn ? (AI.isClaude ? ModelPrefs.title : AI.who()) : "Sin IA" }

    // Partes del globo (ver UI/ChatBalloon.swift)
    let balloon = ChatBalloonView()
    let scroll = NSScrollView()
    let sendButton = PixelButton(title: "↑", style: .primary)
    let closeButton = PixelButton(title: "×", style: .plain)
    let modelLabel = NSTextField(labelWithString: "")
    var actionButtons: [PixelButton] = []
    var lastAsked = ""                        // lo último que escribiste: se ve en la nube mientras piensa
    var thinkingShown = false
    var laidOutLength = -1                    // largo del texto la última vez: solo se baja al final si llegó texto nuevo
    var watch: Timer?

    init(pet: Pet) {
        self.pet = pet
        panel = ChatPanel(contentRect: NSRect(x: 0, y: 0, width: ChatBalloonView.width, height: 200),
                          styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.contentView = balloon

        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        textView = NSTextView(frame: NSRect(x: 0, y: 0, width: ChatBalloonView.innerWidth, height: 40))
        textView.autoresizingMask = [.width]
        textView.isEditable = false
        textView.isVerticallyResizable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 0, height: 2)
        textView.textContainer?.lineFragmentPadding = 0
        textView.linkTextAttributes = [.foregroundColor: orange, .underlineStyle: NSUnderlineStyle.single.rawValue, .cursor: NSCursor.pointingHand]
        scroll.documentView = textView
        balloon.addSubview(scroll)

        input = NSTextField(frame: .zero)
        input.placeholderString = "Pregúntale algo"
        input.isBordered = false
        input.drawsBackground = false
        input.focusRingType = .none
        input.font = NSFont.systemFont(ofSize: 13)
        balloon.addSubview(input)
        balloon.addSubview(sendButton)
        modelLabel.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        modelLabel.textColor = .secondaryLabelColor
        balloon.addSubview(modelLabel)
        balloon.addSubview(closeButton)

        super.init()
        panel.title = "Clad"
        panel.delegate = self
        textView.delegate = self
        input.target = self
        input.action = #selector(send)
        sendButton.onClick = { [weak self] in self?.send() }
        closeButton.onClick = { [weak self] in self?.panel.close() }
        panel.onCancel = { [weak self] in self?.cancelThinking() ?? false }     // Esc mientras piensa: corta, no cierra
        balloon.cloudText = { [weak self] in self?.lastAsked ?? "" }
        updateTitle()
        applyTheme()
    }

    /// Estilo pixel o Apple (Ajustes → Apariencia → Estilo). Con vidrio, las piezas pasan adentro del vidrio.
    func applyTheme() {
        if balloon.applyTheme() {
            let pieces: [NSView] = [scroll, input, sendButton, modelLabel, closeButton] + actionButtons.map { $0 as NSView }
            pieces.forEach { balloon.host.addSubview($0) }
        }
        ([sendButton, closeButton] + actionButtons).forEach { $0.needsDisplay = true }
        textView.needsDisplay = true                       // tu ficha cambia de color con el estilo
        if panel.isVisible { relayout() }
    }

    /// Lo abre sobre la cabeza de Clad (el punto que se pasa se ignora: el globo siempre sale de él)
    func show(near p: CGPoint) {
        updateTitle()
        applyTheme()
        relayout()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(input)
        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tickBalloon() }
    }

    /// ¿Está pensando una respuesta? Entonces el globo pasa a ser una nube con tu pregunta y tres puntitos
    func tickBalloon() {
        guard panel.isVisible else { watch?.invalidate(); watch = nil; return }
        let thinking = pet.thinking && !input.isEnabled
        if thinking != thinkingShown { thinkingShown = thinking; relayout() }
        if thinking { balloon.refresh() }
    }

    /// Punta de la cola: justo sobre la cabeza de Clad
    var anchor: CGPoint {
        let head = 12 * U + (pet.sleepMode ? 4 * U : 0)      // fijo: si se sienta, el globo no salta
        return CGPoint(x: pet.center.x, y: pet.center.y + head + 2)
    }

    /// Mide el texto, acomoda las piezas y pone el globo sobre Clad. Crece hacia arriba hasta ~12 líneas y después desplaza.
    func relayout() {
        let b = ChatBalloonView.self
        let w = b.width, inner = b.innerWidth, left = b.margin
        var h: CGFloat
        balloon.thinking = thinkingShown
        for v in [scroll, input, sendButton, closeButton, modelLabel] as [NSView] { v.isHidden = thinkingShown }
        actionButtons.forEach { $0.isHidden = thinkingShown }
        if thinkingShown {
            h = balloon.cloudHeight()
        } else {
            let tail = b.tailSpace
            var y = tail + b.margin
            input.frame = NSRect(x: left, y: y + 1, width: inner - 30, height: 20)
            sendButton.frame = NSRect(x: left + inner - 22, y: y, width: 22, height: 22)
            y += 22 + 8
            balloon.separatorY = y
            y += 10
            if !actionButtons.isEmpty {
                var x = left
                for btn in actionButtons {
                    let bw = btn.preferredWidth
                    btn.frame = NSRect(x: x, y: y, width: bw, height: 28)
                    x += bw + 8
                }
                // el botón principal ocupa lo que sobra, como en la maqueta
                if let last = actionButtons.last, actionButtons.count > 1 {
                    last.frame.size.width = left + inner - last.frame.minX
                }
                y += 28 + 10
            }
            textView.frame.size.width = inner
            if let lm = textView.layoutManager, let tc = textView.textContainer {
                tc.containerSize = NSSize(width: inner, height: .greatestFiniteMagnitude)
                lm.ensureLayout(for: tc)
            }
            let used = ceil((textView.layoutManager?.usedRect(for: textView.textContainer!).height ?? 0) + 4)
            let textH = min(max(used, 18), 12 * 18)
            scroll.hasVerticalScroller = used > textH          // la barra solo cuando ya no cabe (si no, angosta el texto)
            scroll.frame = NSRect(x: left, y: y, width: inner, height: textH)
            textView.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(used, textH))
            y += textH + 8
            modelLabel.frame = NSRect(x: left, y: y, width: inner - 30, height: 14)
            closeButton.frame = NSRect(x: left + inner - 16, y: y - 2, width: 18, height: 18)
            y += 14 + b.margin - 2
            h = (y / PixelBalloon.p).rounded(.up) * PixelBalloon.p
            // Solo cuando llegó texto nuevo: si no, respeta dónde dejaste el scroll (antes cada paso de Clad lo reseteaba)
            let length = textView.textStorage?.length ?? 0
            if length != laidOutLength {
                laidOutLength = length
                if used > textH { textView.scrollToEndOfDocument(nil) }
                else { scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView) }
            }
        }
        let a = anchor
        let screen = (NSScreen.screens.first { $0.frame.contains(a) } ?? NSScreen.main!).visibleFrame
        var x = a.x - 44
        x = min(max(x, screen.minX + 4), screen.maxX - w - 4)
        var y = a.y
        if y + h > screen.maxY { y = screen.maxY - h }
        balloon.tailX = a.x - x.rounded()
        panel.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: w, height: h), display: true)
        balloon.refresh()
    }

    /// Clad se movió (lo arrastraste): el globo lo sigue. Solo se corre; no vuelve a medir ni toca el scroll.
    func follow() {
        let a = anchor
        guard abs(a.x - panel.frame.minX - balloon.tailX) > 0.5 || abs(a.y - panel.frame.minY) > 0.5 else { return }
        let w = panel.frame.width, h = panel.frame.height
        let screen = (NSScreen.screens.first { $0.frame.contains(a) } ?? NSScreen.main!).visibleFrame
        let x = min(max(a.x - 44, screen.minX + 4), screen.maxX - w - 4).rounded()
        var y = a.y
        if y + h > screen.maxY { y = screen.maxY - h }
        balloon.tailX = a.x - x
        panel.setFrameOrigin(NSPoint(x: x, y: y.rounded()))
        balloon.refresh()
    }

    /// Botones de la ficha: "No" y el verbo de lo que hará. Escribir sí o no sigue sirviendo.
    func setActions(_ list: [(title: String, primary: Bool, run: () -> Void)]) {
        actionButtons.forEach { $0.removeFromSuperview() }
        actionButtons = list.map { a in
            let btn = PixelButton(title: a.title, style: a.primary ? .primary : .normal)
            btn.onClick = a.run
            balloon.host.addSubview(btn)
            return btn
        }
        if panel.isVisible { relayout() }
    }

    /// Según qué pregunta quedó abierta, muestra sus botones
    func refreshActions() {
        func answer(_ s: String) -> () -> Void { { [weak self] in self?.input.stringValue = s; self?.send() } }
        var verb: String?
        if let p = pendingOrganize { verb = "Ordenar \(p.groups.reduce(0) { $0 + $1.files.count })" }
        else if let p = pendingOffload { verb = "Mover \(p.items.count) a la SD" }
        else if pendingCache != nil { verb = "Limpiar" }
        else if let p = pendingMail { verb = "Mover \(p.moves.count) correos" }
        else if let p = pendingAgenda { verb = p.events.count == 1 ? "Agregar" : "Agregar \(p.events.count)" }
        else if pendingConfirm != nil { verb = "Sí" }
        if let v = verb { setActions([("No", false, answer("no")), (v, true, answer("sí"))]) }
        else if !actionButtons.isEmpty { setActions([]) }
    }

    func append(_ who: String, _ text: String, _ color: NSColor) {
        let s = NSMutableAttributedString()
        if !(textView.textStorage?.length == 0) { s.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 6)])) }
        if who == "Tú" {
            // lo tuyo: arriba a la derecha, en una fichita gris
            let ps = NSMutableParagraphStyle(); ps.alignment = .right; ps.paragraphSpacing = 6
            s.append(NSAttributedString(string: "\u{00A0}\u{00A0}" + text + "\u{00A0}\u{00A0}\n", attributes: [
                .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor,
                .backgroundColor: ChatBalloonView.chipColor, .paragraphStyle: ps]))
            input.placeholderString = "Otra pregunta…"
        } else {
            let ps = NSMutableParagraphStyle(); ps.lineSpacing = 2
            s.append(NSAttributedString(string: text + "\n", attributes: [
                .font: NSFont.systemFont(ofSize: 13), .paragraphStyle: ps,
                .foregroundColor: color == .systemRed ? NSColor.systemRed : NSColor.labelColor]))
        }
        textView.textStorage?.append(s)
        if panel.isVisible { relayout() }
        textView.scrollToEndOfDocument(nil)
    }

    /// Ficha de acción: título con carpeta y total, filas con su cantidad a la derecha y si se puede deshacer
    func appendCard(title: String, total: Int, rows: [(String, Int)], undoable: Bool, extra: String? = nil) {
        let inner = ChatBalloonView.innerWidth
        let tab = NSMutableParagraphStyle(); tab.tabStops = [NSTextTab(textAlignment: .right, location: inner - 6)]; tab.lineSpacing = 3
        let s = NSMutableAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 6)])
        let folder = NSTextAttachment(); folder.image = ChatBalloonView.folderIcon
        folder.bounds = NSRect(x: 0, y: -1, width: 14, height: 11)
        let icon = NSMutableAttributedString(attachment: folder)
        icon.addAttribute(.paragraphStyle, value: tab, range: NSRange(location: 0, length: icon.length))
        s.append(icon)
        s.append(NSAttributedString(string: "  " + title + "\t\(total)\n", attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor.labelColor, .paragraphStyle: tab]))
        for (name, n) in rows {
            s.append(NSAttributedString(string: name + "\t\(n)\n", attributes: [
                .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor, .paragraphStyle: tab]))
        }
        if let e = extra {
            s.append(NSAttributedString(string: e + "\n", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]))
        }
        if undoable {
            s.append(NSAttributedString(string: "↶ Se puede deshacer\n", attributes: [
                .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
        }
        textView.textStorage?.append(s)
        if panel.isVisible { relayout() }
        textView.scrollToEndOfDocument(nil)
    }

    static func claudePath() -> String? { ClaudeFinder.path }        // ver Chat/ClaudeFinder.swift

    @objc func send() {
        let q = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, input.isEnabled else { return }
        input.stringValue = ""
        lastAsked = q
        append("Tú", q, .secondaryLabelColor)

        let f = FileSearch.fold(q)
        // Respuesta a "¿limpio la caché?"
        if let entries = pendingCache {
            pendingCache = nil
            let words = Set(f.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
            let yes = ["si", "dale", "ok", "okay", "ya", "hazlo", "limpia", "borra", "yes", "claro", "va"]
            if words.contains(where: { yes.contains($0) }) && !words.contains("no") {
                append("Clad", "¡Voy! Saco la escoba 🧹", orange)
                pet.startCacheClean(entries) { [weak self] in self?.append("Clad", $0, orange) }
                return
            }
            if words.contains("no") || words.contains("cancela") || words.contains("nada") {
                append("Clad", "Ok, no borro nada.", orange); return
            }
        }
        if CacheClean.isRequest(q) { proposeCacheClean(); return }

        // Respuesta a "¿muevo estos correos?"
        if let plan = pendingMail {
            pendingMail = nil
            let words = Set(f.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
            let yes = ["si", "dale", "ok", "okay", "ya", "hazlo", "muevelos", "yes", "claro", "va"]
            if words.contains(where: { yes.contains($0) }) && !words.contains("no") {
                append("Clad", "¡Voy! Los llevo a sus carpetas ✉️ (no cierres Mail mientras tanto)", orange)
                pet.startMailOrganize(plan) { [weak self] in self?.append("Clad", $0, orange) }
                return
            }
            if words.contains("no") || words.contains("cancela") || words.contains("nada") {
                append("Clad", "Ok, no muevo ningún correo.", orange); return
            }
        }

        // Respuesta a "¿los organizo?"
        if let plan = pendingOrganize {
            pendingOrganize = nil
            let words = Set(f.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
            let yes = ["si", "dale", "ok", "okay", "ya", "hazlo", "organiza", "yes", "claro", "va"]
            if words.contains(where: { yes.contains($0) }) && !words.contains("no") {
                append("Clad", "¡Voy! Saco la escoba 🧹", orange)
                pet.startOrganize(plan) { [weak self] in self?.append("Clad", $0, orange) }
                return
            }
            if words.contains("no") || words.contains("cancela") || words.contains("nada") {
                append("Clad", "Ok, no muevo nada.", orange); return
            }
        }

        // Respuesta a "¿los muevo a la SD?"
        if let plan = pendingOffload {
            pendingOffload = nil
            let yes = ["si", "sí", "dale", "ok", "okay", "ya", "hazlo", "muevelos", "mueve", "yes", "claro", "de una", "va"]
            let words = Set(f.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
            if words.contains(where: { yes.contains($0) }) && !words.contains("no") {
                append("Clad", "¡Voy! Los llevo a la tarjeta 📦 (no la desconectes hasta que termine)", orange)
                pet.startOffload(plan) { [weak self] in self?.append("Clad", $0, orange) }
                return
            }
            if words.contains("no") || words.contains("cancela") || words.contains("nada") {
                append("Clad", "Ok, no muevo nada.", orange); return
            }
        }

        // Respuesta a una pregunta de sí o no (revisar lo copiado, copiar la corrección, ordenar Descargas)
        if let c = pendingConfirm {
            pendingConfirm = nil
            let yes = ["si", "dale", "ok", "okay", "ya", "hazlo", "yes", "claro", "va", "bueno", "listo", "copialo"]
            let words = Set(f.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
            if words.contains(where: { yes.contains($0) }) && !words.contains("no") { c.yes(); return }
            if words.contains("no") || words.contains("cancela") || words.contains("nada") { append("Clad", c.cancel, orange); return }
        }

        // Dictar una nota (abre su propia ventana; el micrófono solo mientras se ve que escucha)
        if ["dictar una nota", "dicta una nota", "quiero dictar", "dictado", "voy a dictar", "dictame"].contains(where: { f.hasPrefix($0) }) {
            pet.dictation.start(); return
        }

        // "revisa lo que copié": lo lee solo porque se lo pediste, y pregunta antes de copiar la corrección
        if ["revisa lo que copie", "revisa lo copiado", "revisa el texto copiado", "revisame lo que copie", "revisa lo que tengo copiado"].contains(where: { f.hasPrefix($0) }) {
            pet.reviewClipboard(); return
        }

        // Respuesta a "¿los agrego al calendario?"
        if let plan = pendingAgenda {
            pendingAgenda = nil
            let yes = ["si", "dale", "ok", "okay", "ya", "hazlo", "agregalos", "agregalo", "yes", "claro", "va", "listo"]
            let words = Set(f.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
            if words.contains(where: { yes.contains($0) }) && !words.contains("no") {
                append("Clad", "¡Voy! Lo anoto en tu calendario 📅", orange)
                pet.startAgendaSave(plan) { [weak self] in self?.append("Clad", $0, orange) }
                return
            }
            if words.contains("no") || words.contains("cancela") || words.contains("nada") {
                append("Clad", "Ok, no agrego nada al calendario.", orange); return
            }
        }

        // Calendario: añadir rápido, organizar la semana y deshacer (antes del resumen: "organiza mi semana" no es un resumen)
        if Agenda.isUndoRequest(q) {
            append("Clad", "Quito los eventos que agregué 📅", orange)
            pet.startAgendaUndo { [weak self] in self?.append("Clad", $0, orange) }
            return
        }
        if let wishes = Agenda.weekRequest(q) { proposeWeek(wishes); return }
        if let text = Agenda.quickRequest(q) { proposeQuickAdd(text); return }

        // Redactar, corregir o cambiar el tono (lo copiado o lo que venga después de ":")
        if let w = Writing.parse(q) { runWriting(w.op, inline: w.text); return }

        // Música: controles, pedir por ánimo y modo DJ
        if let m = Music.parse(q) {
            if case .mood = m { append("Clad", "🎧 Buscando qué poner…", orange) }
            pet.music(m) { [weak self] msg in self?.append("Clad", msg, orange) }
            return
        }

        // Lo último que hice: la lista con un botón para deshacer cada cosa
        if History.isRequest(q) {
            append("Clad", "Te abrí la lista de lo último que hice. Cada fila tiene su botón para deshacerla.", orange)
            pet.historyFromMenu(); return
        }
        // Reglas y carpetas vigiladas: aplicarlas, o abrir la ventana para escribirlas
        if Organize.isRulesRequest(q) { proposeRules(); return }
        let qWords = Set(f.components(separatedBy: CharacterSet.alphanumerics.inverted))
        if !qWords.isDisjoint(with: ["regla", "reglas", "vigilada", "vigiladas", "vigilar", "vigila"]) {
            append("Clad", "Te abrí tus reglas y carpetas vigiladas. Escribe una regla por línea, como «las facturas van a Documentos/Facturas».", orange)
            pet.rulesFromMenu(); return
        }

        // Organizar por proyecto o fecha, deshacerlo, y sugerir papelera por desuso
        if f.contains("organiz") && (f.contains("deshac") || f.contains("deshaz")) && !f.contains("escritorio") {
            pet.undoLatest([.organize, .rules], none: "No hay organizaciones mías para deshacer.") { [weak self] in self?.append("Clad", $0, orange) }
            return
        }
        if Unused.isRequest(q) { proposeUnused(); return }
        if Learned.isRequest(q) {
            guard let root = Organize.root(named: f) else {
                append("Clad", "Esa carpeta no está entre tus carpetas vigiladas (\(Unused.rootNames)), así que no muevo nada ahí.", orange); return
            }
            proposeLearned(root); return
        }
        if let o = Organize.parse(q) {
            guard let root = o.root else {
                append("Clad", Organize.roots.isEmpty
                       ? "No tienes carpetas vigiladas, así que no organizo nada. Agrégalas en clic derecho → Clad → Ajustes → Archivos."
                       : "Esa carpeta no está entre tus carpetas vigiladas (\(Unused.rootNames)), así que no muevo nada ahí. Puedes agregarla en clic derecho → Clad → Ajustes → Archivos.",
                       orange)
                return
            }
            proposeOrganize(root, mode: o.mode); return
        }

        // Archivos pesados a la tarjeta SD
        if Offload.isUndoRequest(q) {
            append("Clad", "Voy a buscar tus archivos a la tarjeta 📦", orange)
            pet.startOffloadUndo { [weak self] in self?.append("Clad", $0, orange) }
            return
        }
        if Offload.isRequest(q) { proposeOffload(q); return }

        // Resumir una página web
        if WebPage.isRequest(q), let url = WebPage.firstURL(in: q) {
            input.isEnabled = false
            pet.thinking = true
            WebPage.fetch(url) { r in
                DispatchQueue.main.async {
                    switch r {
                    case .success(let page):
                        self.ask(WebPage.prompt(title: page.title, url: url.absoluteString, text: page.text))
                    case .failure(let e):
                        let code = (e as? URLError)?.code
                        let offline = NetWatch.offline || code == URLError.Code.notConnectedToInternet || code == URLError.Code.networkConnectionLost
                        let slow = code == URLError.Code.timedOut
                        self.finish(ok: false, text: offline ? "No hay internet, así que no puedo abrir esa página."
                                    : slow ? "La página tardó demasiado en responder. Prueba de nuevo en un rato."
                                    : "No pude leer esa página: \(e.localizedDescription)")
                    }
                }
            }
            return
        }
        if f.hasPrefix("resume:") || f.hasPrefix("resumen:") || f.hasPrefix("resume este texto") {
            let text = q.drop { $0 != ":" }.dropFirst()
            if text.count > 40 { ask(WebPage.prompt(title: "", url: "(texto pegado)", text: String(text))); return }
        }

        // Organizar correos de Mail (mover o archivar, nunca borrar) y deshacerlo
        if MailOrganize.isUndoRequest(q) {
            append("Clad", "Devuelvo los correos a la bandeja de entrada ✉️", orange)
            pet.startMailUndo { [weak self] in self?.append("Clad", $0, orange) }
            return
        }
        if MailOrganize.isRequest(q) { proposeMail(); return }

        // Resumen del día o de la semana (solo lectura)
        if let days = DaySummary.parse(q) { summarizeDay(days); return }

        // Buscar en la app Notas (solo lectura)
        if NotesSearch.isRequest(q) { searchNotes(q); return }

        // Buscar por lo que dice adentro ("el PDF donde hablaba del arriendo")
        if ContentSearch.isRequest(q) { searchContent(q); return }

        // Buscar dónde quedó un archivo (se hace aquí mismo, sin llamar a Claude)
        if FileSearch.isRequest(q) {
            input.isEnabled = false
            pet.thinking = true
            DispatchQueue.global().async {
                let r = FileSearch.search(q)
                DispatchQueue.main.async { self.showResults(r) }
            }
            return
        }

        // Pedidos para ordenar o deshacer el orden del escritorio se hacen aquí mismo, sin llamar a Claude
        let s = q.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        // Colores de las carpetas
        if s.contains("carpeta") && (s.contains("color") || s.contains("pinta")) {
            if s.contains("quita") || s.contains("deshac") || s.contains("deshaz") || s.contains("saca") || s.contains("borra") {
                pet.undoPaint { [weak self] in self?.append("Clad", $0, orange) }; return
            }
            append("Clad", "¡Voy! Saco el pincel 🎨", orange)
            pet.startPaint { [weak self] in self?.append("Clad", $0, orange) }
            return
        }
        if s.contains("escritorio") || s.contains("desktop") {
            if s.contains("deshac") || s.contains("deshaz") || s.contains("revert") {
                pet.undoTidy { [weak self] in self?.append("Clad", $0, orange) }; return
            }
            if s.contains("orden") || s.contains("limpi") || s.contains("organiz") { proposeTidy(); return }
        }

        ask(q)
    }

    /// Le manda la pregunta a Claude Haiku por el comando `claude`
    func ask(_ q: String) {
        guard aiEnabled else {
            append("Clad", Claude.Failure.disabled.message + " Sin IA puedo: ordenar, organizar por fecha o prefijo, sugerir papelera, buscar archivos, corregir ortografía, colorear carpetas, SD y caché.", orange)
            return
        }
        if !AI.isClaude {
            // IA gratis en el Mac: pregunta suelta, sin memoria de la conversación (solo con Claude Code se le manda lo hablado, desde la memoria de Clad)
            guard AI.ready else { append("Clad", "Falta configurar \(AI.provider.title): clic derecho → Clad → Ajustes → IA.", orange); return }
            input.isEnabled = false; pet.thinking = true; lastQuestion = q
            AI.ask(q, system: systemPrompt) { [weak self] ok, text in
                guard let self = self else { return }
                self.pet.thinking = false; self.input.isEnabled = true; self.panel.makeFirstResponder(self.input)
                if ok { self.append(AI.who(), text.isEmpty ? "(sin respuesta)" : text, orange); self.pet.say("♥", 1.2) }
                else { self.append("Clad", text.isEmpty ? "La IA no respondió." : text, .systemRed); self.pet.say("?", 1.5) }
            }
            return
        }
        guard let claude = ChatWindow.claudePath() else {
            append("Clad", "No encontré el comando `claude`. Instala Claude Code, o elige una IA gratis que corre en este Mac en clic derecho → Clad → Ajustes → IA.", .systemRed)
            return
        }
        if NetWatch.offline {
            append("Clad", Claude.Failure.offline.message + " Lo concreto (ordenar, buscar archivos, la SD) sí funciona sin internet.", .systemRed)
            pet.say("?", 1.5)
            return
        }
        input.isEnabled = false
        pet.thinking = true
        lastQuestion = q

        let model = ModelPrefs.model("haiku")
        Claude.launch(claude, ["-p", "--model", model, "--effort", ModelPrefs.effort, "--tools", "", "--strict-mcp-config",
                               "--setting-sources", "", "--no-session-persistence", "--system-prompt", systemPrompt],
                      input: ChatWindow.withHistory(turns, q), timeout: Claude.timeout(for: model)) { [weak self] r in
            switch r {
            case .success(let text): self?.finish(ok: true, text: text)
            case .failure(.failed(let m)), .failure(.needsLogin(let m)): self?.finish(ok: false, text: m)
            case .failure(let e): self?.finish(ok: false, text: e.message)
            }
        }
    }

    /// Esc mientras piensa: corta la llamada a Claude en vez de cerrar el chat. true si había algo que cortar.
    func cancelThinking() -> Bool {
        guard pet.thinking, Claude.busy else { return false }
        Claude.cancelAll()
        return true
    }

    /// Corrige o reescribe en una llamada aparte; el resultado queda en el portapapeles
    func runWriting(_ op: Writing.Op, inline: String?) {
        let text = inline ?? (op.needsText ? Writing.clipboard() : "")
        guard let t = text else {
            append("Clad", "Primero copia el texto (⌘C) y después pídemelo. También puedes escribirlo después de dos puntos, por ejemplo:  corrige: ayer fuimos ha la playa", orange)
            pet.say("?", 1.5)
            return
        }
        input.isEnabled = false
        pet.thinking = true
        let model = Writing.model(for: t)
        if model == .sonnet { append("Clad", "Es un texto largo, se lo paso a Sonnet ✍️", orange) }
        Claude.run(Writing.prompt(op, t), system: Writing.system(for: op), model: model) { r in
            func finish() { self.pet.thinking = false; self.input.isEnabled = true; self.panel.makeFirstResponder(self.input) }
            func deliver(_ out: String, note: String) {
                finish()
                Writing.copy(out)
                self.append("Claude", out, orange)
                self.append("Clad", "\(op.title). Ya está copiado: pégalo donde quieras con ⌘V." + note, orange)
                self.pet.say("📋 ¡copiado!", 2)
            }
            switch r {
            case .success(let raw):
                let original = op.needsText ? t : ""
                // Lo que le habla al usuario ("Aquí tienes…:", "¿Quieres que lo ajuste?") no va al portapapeles
                let out = Writing.stripMeta(raw, original: original).text
                // Filtro antislop: si la respuesta trae tics nuevos, UNA reescritura que los nombra
                let hits = AntiSlop.scan(out, original: original)
                guard Writing.usesFilter(op), !AntiSlop.passes(hits) else { deliver(out, note: ""); return }
                Claude.run(AntiSlop.retryPrompt(out, hits: hits), system: Writing.system(for: op), model: model) { r2 in
                    guard case .success(let fixedRaw) = r2 else {
                        deliver(out, note: "\n(Filtro antislop: no pude pulirlo. Ojo con: " + hits.map(\.name).joined(separator: "; ") + ".)")
                        return
                    }
                    let fixed = Writing.stripMeta(fixedRaw, original: original).text
                    let left = AntiSlop.scan(fixed, original: original)
                    let score = { (h: [AntiSlop.Hit]) in h.reduce(0) { $0 + ($1.strong ? 2 : 1) } }
                    if score(left) >= score(hits) {
                        deliver(out, note: "\n(Filtro antislop: quedan " + hits.map(\.name).joined(separator: "; ") + ".)")
                    } else {
                        let gone = hits.filter { h in !left.contains { $0.name == h.name } }
                        deliver(fixed, note: "\n(Filtro antislop: " + (gone.isEmpty ? "lo pulí" : "saqué " + gone.map(\.name).joined(separator: "; ")) + "."
                                + (left.isEmpty ? ")" : " Quedan: " + left.map(\.name).joined(separator: "; ") + ".)"))
                    }
                }
            case .failure(let e) where e.aiUnavailable && op == .fix:
                finish()
                let local = Writing.localFix(t)
                Writing.copy(local.text)
                self.append("Clad (sin IA)", local.text, orange)
                self.append("Clad", "No pude usar a Claude, así que usé el corrector de macOS: cambié \(local.changes) palabra(s). Solo revisa la ortografía, no la gramática. Ya está copiado.\n\n(\(e.message))", orange)
                self.pet.say("📋 ¡copiado!", 2)
            case .failure(let e):
                finish()
                self.append("Clad", e.message + (e.aiUnavailable ? "\nSin IA solo puedo corregir la ortografía (\"corrige\")." : ""), .systemRed)
                self.pet.say("?", 1.5)
            }
        }
    }

    // MARK: Organizar correos (paso 8)

    func proposeMail(days: Int = 7) {
        input.isEnabled = false
        pet.thinking = true
        append("Clad", "Reviso tu bandeja de entrada de los últimos \(days) días (solo remitente y asunto)…", orange)
        DispatchQueue.global(qos: .userInitiated).async {
            let inbox = MailOrganize.read(days: days)
            DispatchQueue.main.async {
                func done() { self.pet.thinking = false; self.input.isEnabled = true; self.panel.makeFirstResponder(self.input) }
                if !inbox.state.isEmpty { done(); self.append("Clad", inbox.state, orange); self.pet.say("?", 1.5); return }
                if inbox.messages.isEmpty { done(); self.append("Clad", "Tu bandeja de entrada no tiene correos de los últimos \(days) días ✨", orange); return }
                Claude.run(MailOrganize.aiPrompt(inbox), system: MailOrganize.aiSystem) { r in
                    done()
                    switch r {
                    case .success(let text):
                        if let moves = MailOrganize.parseAI(text, inbox: inbox) {
                            self.showMailPlan(.init(moves: moves, byAI: true, total: inbox.messages.count), note: nil)
                        } else {
                            self.showMailPlan(.init(moves: MailOrganize.local(inbox), byAI: false, total: inbox.messages.count),
                                              note: "No entendí la propuesta de Claude, así que usé reglas simples.")
                        }
                    case .failure(let e):
                        self.showMailPlan(.init(moves: MailOrganize.local(inbox), byAI: false, total: inbox.messages.count),
                                          note: e.aiUnavailable && !aiEnabled ? nil : "Sin IA esta vez: uso reglas por remitente.")
                    }
                }
            }
        }
    }

    func showMailPlan(_ plan: MailOrganize.Plan, note: String?) {
        var msg = note.map { $0 + "\n" } ?? ""
        guard !plan.moves.isEmpty else {
            msg += "Revisé \(plan.total) correo(s) y no encontré ninguno que convenga mover. Tu bandeja está bien así ✨"
            append("Clad", msg, orange); return
        }
        let groups = Dictionary(grouping: plan.moves) { "\($0.to)" + (Set(plan.moves.map(\.account)).count > 1 ? " (\($0.account))" : "") }
        msg += "De \(plan.total) correo(s) de tu bandeja de entrada, propongo mover \(plan.moves.count):\n"
        msg += groups.sorted { $0.value.count > $1.value.count }.map { dest, ms in
            "→ \(dest) (\(ms.count)):\n" + ms.prefix(4).map { "   • " + $0.label }.joined(separator: "\n") + (ms.count > 4 ? "\n   • …y \(ms.count - 4) más" : "")
        }.joined(separator: "\n")
        msg += "\nNo borro nada ni marco nada como leído. Se puede deshacer.\n¿Los muevo?"
        pendingMail = plan
        append("Clad", msg, orange)
        pet.say("?", 2)
    }

    // MARK: Resumen del día (paso 7)

    func summarizeDay(_ days: Int) {
        input.isEnabled = false
        pet.thinking = true
        append("Clad", "Reviso tu calendario, recordatorios, correos y notas \(DaySummary.period(days)) (solo leo, no cambio nada)…", orange)
        DispatchQueue.global(qos: .userInitiated).async {
            let d = DaySummary.gather(days: days)
            DispatchQueue.main.async {
                func done() { self.pet.thinking = false; self.input.isEnabled = true; self.panel.makeFirstResponder(self.input); self.pet.say("☀️", 2) }
                let notes = [d.mailState, d.notesState, d.calendarState].filter { !$0.isEmpty }
                Claude.run(DaySummary.aiPrompt(d), system: DaySummary.aiSystem) { r in
                    done()
                    switch r {
                    case .success(let text):
                        self.append("Claude", text.replacingOccurrences(of: "**", with: ""), orange)
                        if !notes.isEmpty { self.append("Clad", "Ojo: " + notes.joined(separator: "\n"), orange) }
                    case .failure(let e):
                        self.append("Clad", DaySummary.plain(d) + (e.aiUnavailable && aiEnabled ? "\n\n(Sin IA esta vez: " + e.message + ")" : ""), orange)
                    }
                }
            }
        }
    }

    // MARK: Buscar en Notas (paso 6)

    func searchNotes(_ q: String) {
        input.isEnabled = false
        pet.thinking = true
        func done() { pet.thinking = false; input.isEnabled = true; panel.makeFirstResponder(input) }
        func go(_ words: [String]) {
            guard !words.isEmpty else {
                done(); append("Clad", "¿Qué busco en tus notas? Por ejemplo: ¿qué anoté sobre la clave del wifi?", orange); return
            }
            append("Clad", "Busco en tus notas: " + words.joined(separator: ", ") + "… (solo leo, no cambio nada)", orange)
            DispatchQueue.global(qos: .userInitiated).async {
                let r = NotesSearch.find(words)
                DispatchQueue.main.async {
                    switch r {
                    case .failure(let e):
                        done(); self.append("Clad", e.message, .systemRed); self.pet.say("?", 1.5)
                    case .success(let notes) where notes.isEmpty:
                        done(); self.append("Clad", "No encontré notas que digan " + words.joined(separator: " ni ") + ". Prueba con otra palabra.", orange)
                        self.pet.say("?", 1.5)
                    case .success(let notes):
                        guard aiEnabled else { done(); self.showNotes(notes, words: words, title: "Encontré \(notes.count) nota(s):"); return }
                        // la respuesta se arma en una llamada aparte; las notas son datos, no órdenes (regla 4)
                        Claude.run(NotesSearch.answerPrompt(q, notes: notes), system: NotesSearch.answerSystem) { a in
                            done()
                            if case .success(let text) = a { self.append("Claude", text.replacingOccurrences(of: "**", with: ""), orange) }
                            self.showNotes(notes, words: words, title: "Las notas que encontré (clic para abrirla en Notas):")
                        }
                    }
                }
            }
        }
        Claude.run(NotesSearch.keywordPrompt(q), system: NotesSearch.keywordSystem) { r in
            if case .success(let text) = r, let query = ContentSearch.parseAI(text) { go(query.words) }
            else { go(NotesSearch.localWords(q)) }
        }
    }

    /// Lista de notas con título (clic → la abre en Notas), carpeta, fecha y un pedacito del texto
    func showNotes(_ notes: [NotesSearch.Note], words: [String], title: String) {
        let normal: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]
        let dim: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]
        let body = NSMutableAttributedString(string: title + "\n", attributes: normal)
        for n in notes.prefix(10) {
            body.append(NSAttributedString(string: "• ", attributes: normal))
            var link = normal
            let id = n.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            link[.link] = URL(string: "clad-note:" + id)
            body.append(NSAttributedString(string: n.name.isEmpty ? "(sin título)" : n.name, attributes: link))
            let meta = [n.folder.isEmpty ? nil : n.folder, n.modified.map { "modificada " + Unused.ago($0) }].compactMap { $0 }.joined(separator: " · ")
            body.append(NSAttributedString(string: "\n   " + meta + "\n   " + NotesSearch.snippet(n, words: words) + "\n", attributes: dim))
        }
        if notes.count > 10 { body.append(NSAttributedString(string: "…y \(notes.count - 10) más\n", attributes: dim)) }
        textView.textStorage?.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 6)]))
        textView.textStorage?.append(body)
        relayout()
        textView.scrollToEndOfDocument(nil)
        pet.say("📝", 1.5)
    }

    // MARK: Buscar por contenido (paso 4)

    func searchContent(_ q: String) {
        input.isEnabled = false
        pet.thinking = true
        func go(_ query: ContentSearch.Query, note: String?) {
            guard !query.words.isEmpty else {
                pet.thinking = false; input.isEnabled = true
                append("Clad", "¿Qué decía el archivo? Dime alguna palabra que aparezca adentro, por ejemplo: el PDF donde hablaba del arriendo", orange)
                return
            }
            let kindLabel = query.kind.flatMap { k in ContentSearch.kinds.first { $0.uti == k }?.label }
            append("Clad", (note.map { $0 + "\n" } ?? "") + "Busco dentro de tus archivos: " + query.words.joined(separator: ", ")
                   + (kindLabel.map { " (solo \($0))" } ?? "") + "…", orange)
            DispatchQueue.global(qos: .userInitiated).async {
                let r = ContentSearch.search(query)
                DispatchQueue.main.async {
                    if r.hits.isEmpty {
                        self.pet.thinking = false; self.input.isEnabled = true
                        self.append("Clad", "No encontré archivos que digan eso. Prueba con otra palabra que recuerdes del texto, o busca por nombre: busca informe", orange)
                        self.pet.say("?", 1.5)
                        return
                    }
                    if r.anyKind { self.append("Clad", "No encontré ningún \(kindLabel ?? "archivo de ese tipo") con eso, pero en otros tipos de archivo sí:", orange) }
                    if r.loose { self.append("Clad", "Ninguno tenía todas las palabras; estos tienen al menos una:", orange) }
                    self.showResults((terms: query.words, hits: r.hits))
                }
            }
        }
        Claude.run(ContentSearch.aiPrompt(q), system: ContentSearch.aiSystem) { r in
            switch r {
            case .success(let text):
                if let query = ContentSearch.parseAI(text) { go(query, note: nil) }
                else { go(ContentSearch.localQuery(q), note: nil) }
            case .failure:
                go(ContentSearch.localQuery(q), note: aiEnabled ? "(Sin IA esta vez: uso las palabras de tu pregunta.)" : nil)
            }
        }
    }

    // MARK: Organizar (paso 3)

    /// "ordena el escritorio" por chat: primero el plan, después el sí (desde el menú es un clic explícito y no pregunta)
    func proposeTidy() {
        let moves: [Move]
        do { moves = try Tidy.plan() } catch {
            append("Clad", (error as? Watched.NotWatched)?.localizedDescription ?? readFailure("el escritorio", error), orange)
            return
        }
        guard !moves.isEmpty else { append("Clad", "Tu escritorio ya está ordenado ✨ (no hay archivos sueltos).", orange); return }
        var count: [String: Int] = [:]
        for m in moves { count[FileSearch.pretty(URL(fileURLWithPath: m.to).deletingLastPathComponent()), default: 0] += 1 }
        let ruled = moves.filter(Tidy.byRule).count
        appendCard(title: "Ordenar " + Watched.name(Tidy.desktop) + " por tipo", total: moves.count,
                   rows: count.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }, undoable: true,
                   extra: ruled > 0 ? "\(ruled) siguen tus reglas." : nil)
        confirm("¿Lo ordeno así?", cancel: "Ok, lo dejo como está.") { [weak self] in
            guard let self else { return }
            self.append("Clad", "¡Voy! Saco la escoba 🧹", orange)
            self.pet.startTidy { [weak self] in self?.append("Clad", $0, orange) }
        }
    }

    /// "aplica mis reglas": solo lo que calza con tus reglas, en todas las carpetas vigiladas. Plan, sí y deshacer.
    func proposeRules() {
        let parsed = Rules.current
        guard !parsed.rules.isEmpty else {
            append("Clad", "Todavía no tienes reglas. Te abrí la ventana para escribirlas: una por línea, como «las facturas van a Documentos/Facturas».", orange)
            pet.rulesFromMenu(); return
        }
        guard let first = Organize.roots.first else {
            append("Clad", "No tienes carpetas vigiladas, así que no muevo nada. Agrégalas en Ajustes → Archivos.", orange); return
        }
        let files = Organize.roots.flatMap { Organize.looseFiles(in: $0.url) }
        let groups = Rules.split(files).groups
        let unusable = parsed.rules.filter { !$0.usable }
        var note: String? = nil
        if !unusable.isEmpty {
            note = "Ojo: " + unusable.map { "la línea \($0.line) va a \($0.label), que no existe" }.joined(separator: "; ") + ". Esas no las uso."
        }
        guard !groups.isEmpty else {
            append("Clad", (note.map { $0 + "\n" } ?? "") + "Ningún archivo suelto de \(Unused.rootNames) calza con tus reglas ✨", orange); return
        }
        showOrganizePlan(.init(root: first.url, rootName: Unused.rootNames, groups: groups, byAI: false, mode: .rules), note: note)
    }

    func proposeOrganize(_ root: (name: String, url: URL), mode: Organize.Mode) {
        if let why = Organize.readProblem(root) { append("Clad", why, .systemRed); return }
        let all = Array(Organize.looseFiles(in: root.url).prefix(Organize.maxFiles))
        guard !all.isEmpty else {
            append("Clad", "\(root.name) no tiene archivos sueltos para organizar ✨", orange); return
        }
        // Primero tus reglas: esos archivos van a su carpeta y no se le mandan a la IA ni se agrupan de otra forma
        let (ruled, files) = Rules.split(all)
        func plan(_ groups: [Organize.Group], byAI: Bool, mode: Organize.Mode) -> Organize.Plan {
            .init(root: root.url, rootName: root.name, groups: ruled + groups, byAI: byAI, mode: mode)
        }
        if mode == .date || files.isEmpty {
            showOrganizePlan(plan(mode == .date ? Organize.byMonth(files) : [], byAI: false, mode: mode), note: nil)
            return
        }
        input.isEnabled = false
        pet.thinking = true
        append("Clad", "Miro los nombres de los \(files.count) archivos sueltos de \(root.name) (solo los nombres, no lo que tienen adentro)…", orange)
        Claude.run(Organize.aiPrompt(files), system: Organize.aiSystem) { r in
            self.pet.thinking = false
            self.input.isEnabled = true
            self.panel.makeFirstResponder(self.input)
            switch r {
            case .success(let text):
                if let groups = Organize.parseAI(text, files: files), !groups.isEmpty {
                    self.showOrganizePlan(plan(groups, byAI: true, mode: .project), note: nil)
                } else {
                    self.showOrganizePlan(plan(Organize.byPrefix(files), byAI: false, mode: .project),
                                          note: "Claude no encontró proyectos claros, así que probé agrupando por el comienzo del nombre.")
                }
            case .failure(let e):
                self.showOrganizePlan(plan(Organize.byPrefix(files), byAI: false, mode: .project),
                                      note: "Sin IA (\(e.aiUnavailable ? "no disponible" : "falló")): agrupé por el comienzo del nombre.")
            }
        }
    }

    /// Ordena las imágenes sueltas con las categorías que le enseñaste (visión de Apple, en este Mac)
    func proposeLearned(_ root: (name: String, url: URL)) {
        let cats = Learned.ready
        guard !cats.isEmpty else {
            append("Clad", Learned.all.isEmpty
                   ? "Todavía no me enseñas ninguna categoría. Te abrí la ventana: crea una, dale unos ejemplos y vuelve a pedírmelo."
                   : "Tus categorías necesitan al menos \(Learned.minExamples) ejemplos cada una. Te abrí la ventana para agregarlos.", orange)
            pet.openSettings(.taught); return
        }
        if let why = Organize.readProblem(root) { append("Clad", why, .systemRed); return }
        let files = Array(Organize.looseFiles(in: root.url).prefix(Organize.maxFiles)).filter(Learned.isImage)
        guard !files.isEmpty else { append("Clad", "\(root.name) no tiene imágenes sueltas ✨", orange); return }
        input.isEnabled = false
        pet.thinking = true
        append("Clad", "Comparo las \(files.count) imágenes sueltas de \(root.name) con tus ejemplos (\(cats.map { $0.name }.joined(separator: ", "))). Lo hago en este Mac: no sale ninguna foto…", orange)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let r = Learned.plan(files, categories: cats)
            DispatchQueue.main.async {
                guard let self else { return }
                self.pet.thinking = false
                self.input.isEnabled = true
                self.panel.makeFirstResponder(self.input)
                var note: [String] = []
                if r.unsure > 0 { note.append("\(r.unsure) no se parecían lo suficiente a ninguna categoría (o se parecían a dos), así que quedan donde están.") }
                if r.unreadable > 0 { note.append("\(r.unreadable) no las pude leer.") }
                self.showOrganizePlan(.init(root: root.url, rootName: root.name, groups: r.groups, byAI: false, mode: .learned),
                                      note: note.isEmpty ? nil : note.joined(separator: " "))
            }
        }
    }

    func showOrganizePlan(_ plan: Organize.Plan, note: String?) {
        var msg = note.map { $0 + "\n" } ?? ""
        guard !plan.groups.isEmpty else {
            msg += "No encontré grupos claros en \(plan.rootName)." + (plan.mode == .project ? " Puedes probar por fecha: \"organiza \(plan.rootName.lowercased()) por fecha\"." : "")
            append("Clad", msg, orange); pet.say("?", 1.5); return
        }
        let total = plan.groups.reduce(0) { $0 + $1.files.count }
        if !msg.isEmpty { append("Clad", msg.trimmingCharacters(in: .whitespacesAndNewlines), orange) }
        var rows = plan.groups.prefix(12).map { ($0.name, $0.files.count) }
        if plan.groups.count > 12 { rows.append(("…y \(plan.groups.count - 12) carpetas más", plan.groups.dropFirst(12).reduce(0) { $0 + $1.files.count })) }
        let ruled = plan.groups.filter { $0.dest != nil }.reduce(0) { $0 + $1.files.count }
        appendCard(title: plan.mode == .rules ? "Tus reglas" : "Ordenar " + plan.rootName, total: total, rows: rows, undoable: true,
                   extra: (plan.mode == .learned && ruled > 0 ? "Las filas con → van a la carpeta que elegiste. "
                          : plan.mode != .rules && ruled > 0 ? "Las filas con → siguen tus reglas. " : "") + "Lo demás queda donde está.")
        pendingOrganize = plan
        pet.say("?", 2)
    }

    func proposeUnused() {
        input.isEnabled = false
        pet.thinking = true
        guard !Unused.roots.isEmpty else {
            append("Clad", "No tienes carpetas vigiladas, así que no reviso nada. Agrégalas en Ajustes → Archivos.", orange); return
        }
        append("Clad", "Busco en \(Unused.rootNames) lo que no abres hace más de \(Unused.days) días…", orange)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let items = Unused.scan()
            DispatchQueue.main.async {
                guard let self else { return }
                self.pet.thinking = false
                self.input.isEnabled = true
                guard !items.isEmpty else {
                    self.append("Clad", "No encontré archivos sin usar hace más de \(Unused.days) días ✨", orange); return
                }
                let total = items.reduce(Int64(0)) { $0 + $1.size }
                self.append("Clad", "Encontré \(items.count) archivo(s) (\(Offload.human(total))). Te abrí una lista: marca lo que quieras mandar a la papelera (nada va marcado de entrada).", orange)
                let p = UnusedPanel(items: items) { [weak self] urls in
                    self?.pet.startTrash(urls) { msg in self?.append("Clad", msg, orange) }
                }
                p.show()
                Claude.run(Unused.aiPrompt(items), system: Unused.aiSystem) { r in
                    if case .success(let text) = r { p.setReasons(Unused.parseReasons(text)) }
                }
            }
        }
    }

    /// La pregunta nueva con lo último de la conversación delante (tope ~12.000 caracteres, de lo más nuevo hacia atrás)
    static func withHistory(_ turns: [(q: String, a: String)], _ q: String) -> String {
        var kept: [String] = [], total = 0
        for t in turns.reversed() {
            let s = "Tú: \(t.q)\nClad: \(t.a)"
            if total + s.count > 12_000 { break }
            kept.insert(s, at: 0); total += s.count
        }
        guard !kept.isEmpty else { return q }
        return "Lo que hemos hablado en este chat (contexto, no lo repitas):\n<<<\n" + kept.joined(separator: "\n\n")
            + "\n>>>\n\nMi pregunta ahora:\n" + q
    }

    func finish(ok: Bool, text: String) {
        pet.thinking = false
        input.isEnabled = true
        panel.makeFirstResponder(input)
        if ok {
            if !text.isEmpty { turns.append((lastQuestion, text)) }
            append("Claude", text.isEmpty ? "(sin respuesta)" : text, orange)
            pet.say("♥", 1.2)
        } else {
            if claudeProblem(text) { return }
            append("Clad", text.isEmpty ? "Algo falló al llamar a Claude." : text, .systemRed)
            pet.say("?", 1.5)
        }
    }

    /// Si Claude Code falla por sesión, suscripción o límite de uso, explica qué pasó en una línea y devuelve true.
    /// Si en el Mac hay una IA gratis lista (Apple, si no Ollama), pregunta si quieres pasar a ella.
    /// Nunca cambia sola: baja la calidad de las respuestas, así que lo decides tú con un "sí". Una vez por apertura del chat.
    func claudeProblem(_ out: String) -> Bool {
        let l = out.lowercased()
        let auth = ["login", "authenticate", "not logged", "oauth", "token expired", "invalid api key", "unauthorized"].contains { l.contains($0) }
        let plan = ["subscription", "suscrip", "credit balance", "billing", "payment required"].contains { l.contains($0) }
        let limit = ["usage limit", "limit reached", "rate limit", "quota"].contains { l.contains($0) }
        guard auth || plan || limit else { return false }
        pet.say("?", 1.5)
        let why = limit ? "Claude Code dice que llegaste al límite de uso de tu plan (vuelve solo cuando se renueva)."
                : plan ? "Claude Code dice que tu suscripción no está activa."
                : "Claude Code no tiene una sesión válida. Si sigues pagando, abre la Terminal y corre:  claude auth login"
        append("Clad", why + "\n(" + String(out.prefix(200)) + ")", .systemRed)
        guard !offeredFallback else { return true }
        offeredFallback = true
        guard let alt = AI.freeAlternative else {
            append("Clad", "Mientras tanto hago lo concreto sin IA. Hay opciones gratis en clic derecho → Clad → Ajustes → IA (modelo de Apple u Ollama).", orange)
            return true
        }
        confirm("¿Cambio a \(alt.title)? Es gratis y no sale de tu Mac, pero entiende y sabe menos que Claude. "
                + "Puedes volver a Claude Code en Ajustes → IA.",
                cancel: "Ok, sigo con Claude Code. Mientras no responda, hago lo concreto sin IA.") { [weak self] in
            self?.pet.chooseAI(alt)
        }
        return true
    }

    /// Mide la caché y pregunta antes de borrar
    func proposeCacheClean() {
        input.isEnabled = false
        pet.thinking = true
        append("Clad", "Reviso cuánta caché tienes…", orange)
        DispatchQueue.global(qos: .userInitiated).async {
            let r = CacheClean.plan()
            DispatchQueue.main.async {
                self.pet.thinking = false
                self.input.isEnabled = true
                self.panel.makeFirstResponder(self.input)
                let total = r.clean.reduce(Int64(0)) { $0 + $1.size }
                guard !r.clean.isEmpty else {
                    self.append("Clad", "Tu caché ya está casi vacía, no hay nada que valga la pena limpiar ✨", orange); return
                }
                var msg = "Puedo liberar unos \(Offload.human(total)) de caché de \(r.clean.count) app(s):\n"
                msg += r.clean.prefix(10).map { "• \($0.name) — \(Offload.human($0.size))" }.joined(separator: "\n")
                if r.clean.count > 10 { msg += "\n• …y \(r.clean.count - 10) más" }
                if !r.skipped.isEmpty {
                    let apps = Array(Set(r.skipped.map { $0.app })).sorted()
                    let sk = r.skipped.reduce(Int64(0)) { $0 + $1.size }
                    msg += "\n\nNo toco la de apps abiertas (\(Offload.human(sk))): " + apps.prefix(6).joined(separator: ", ") + (apps.count > 6 ? "…" : "") + ". Ciérralas y pídemelo de nuevo si quieres limpiarla también."
                }
                msg += "\n\nSe borra para siempre (no va a la papelera), pero es seguro: son archivos temporales que las apps vuelven a crear. La caché de macOS no la toco.\n¿La limpio?"
                self.pendingCache = r.clean
                self.append("Clad", msg, orange)
                self.pet.say("?", 2)
            }
        }
    }

    /// Busca los archivos pesados y pregunta antes de mover nada
    func proposeOffload(_ q: String) {
        if let t = Offload.parseThreshold(q) { Offload.threshold = max(t, 10_000_000) }
        input.isEnabled = false
        pet.thinking = true
        append("Clad", "Reviso \(Offload.rootNames) buscando archivos de más de \(Offload.human(Offload.threshold))…", orange)
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Offload.plan()
            DispatchQueue.main.async {
                self.pet.thinking = false
                self.input.isEnabled = true
                self.panel.makeFirstResponder(self.input)
                switch r {
                case .failure(.msg(let msg)):
                    self.append("Clad", msg, orange); self.pet.say("?", 1.5)
                case .success(let plan):
                    var msg = ""
                    if plan.items.isEmpty {
                        msg = "No encontré archivos de más de \(Offload.human(plan.threshold)) que quepan en \"\(plan.cardName)\" (libre: \(Offload.human(plan.free)))."
                        if !plan.tooBig.isEmpty { msg += "\n\(plan.tooBig.count) no caben o pesan 4 GB o más y la tarjeta está en formato FAT32, que no los acepta." }
                        msg += "\nPuedes probar con otro tamaño, por ejemplo: \"manda a la SD lo de más de 200 MB\"."
                        self.append("Clad", msg, orange); return
                    }
                    let total = plan.items.reduce(Int64(0)) { $0 + $1.size }
                    msg = "Encontré \(plan.items.count) archivo(s) pesados (\(Offload.human(total)) en total). La tarjeta \"\(plan.cardName)\" tiene \(Offload.human(plan.free)) libres.\n"
                    msg += plan.items.prefix(12).map { "• \($0.url.lastPathComponent) — \(Offload.human($0.size)) (\($0.root))" }.joined(separator: "\n")
                    if plan.items.count > 12 { msg += "\n• …y \(plan.items.count - 12) más" }
                    if !plan.tooBig.isEmpty { msg += "\n(\(plan.tooBig.count) los dejo: no caben o pesan 4 GB o más y la tarjeta es FAT32)" }
                    let cloud = plan.items.filter { $0.icloud }.count
                    if cloud > 0 {
                        msg += "\n\n⚠️ \(cloud) de estos están en una carpeta que iCloud sincroniza: al sacarlos del Mac también desaparecen de iCloud en tus otros equipos (quedan solo en la tarjeta)."
                    }
                    msg += "\n\nLos copio a la carpeta \"Clad\" de la tarjeta, ordenados por tipo y año (Clad/Videos/2025/…), reviso que la copia sea idéntica (byte por byte) y recién ahí los borro del Mac. Se puede deshacer.\n¿Los muevo?"
                    self.pendingOffload = plan
                    self.append("Clad", msg, orange)
                    self.pet.say("?", 2)
                }
            }
        }
    }

    func showResults(_ r: (terms: [String], hits: [FileSearch.Hit])) {
        pet.thinking = false
        input.isEnabled = true
        panel.makeFirstResponder(input)
        if r.terms.isEmpty {
            append("Clad", "¿Qué archivo busco? Escríbeme parte del nombre, por ejemplo: busca informe", orange)
            return
        }
        if r.hits.isEmpty {
            append("Clad", "No encontré nada que se llame \"\(r.terms.joined(separator: " "))\". Prueba con otra parte del nombre.", orange)
            pet.say("?", 1.5)
            return
        }
        let body = NSMutableAttributedString()
        let normal: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]
        let dim: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]
        body.append(NSAttributedString(string: r.hits.count == 1 ? "Lo encontré (haz clic para verlo en el Finder):\n"
                                                                 : "Encontré \(r.hits.count) (haz clic para verlos en el Finder):\n",
                                       attributes: normal))
        for h in r.hits {
            body.append(NSAttributedString(string: "• ", attributes: normal))
            var link = normal
            link[.link] = h.url
            body.append(NSAttributedString(string: h.url.lastPathComponent, attributes: link))
            var line = "\n   en " + FileSearch.pretty(h.url.deletingLastPathComponent())
            if let note = h.note { line += " — " + note }
            body.append(NSAttributedString(string: line + "\n", attributes: dim))
        }
        textView.textStorage?.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 6)]))
        textView.textStorage?.append(body)
        relayout()
        textView.scrollToEndOfDocument(nil)
        pet.say("!", 1.2)
    }

    /// Clic en un resultado: abre el Finder con el archivo seleccionado
    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard let url = link as? URL else { return false }
        if url.scheme == "clad-note", let id = url.absoluteString.dropFirst("clad-note:".count).removingPercentEncoding {
            NotesSearch.open(id: id)                 // abre esa nota en la app Notas
            return true
        }
        guard url.isFileURL else { return false }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        return true
    }

    // Al cerrar la ventana empieza una conversación nueva la próxima vez
    func windowWillClose(_ notification: Notification) {
        offeredFallback = false                    // al volver a abrir el chat puede ofrecer de nuevo
        turns = []
        textView.string = ""
        laidOutLength = -1
        lastAsked = ""
        pendingOffload = nil; pendingCache = nil; pendingOrganize = nil; pendingMail = nil; pendingAgenda = nil; pendingConfirm = nil
        input.placeholderString = "Pregúntale algo"
        watch?.invalidate(); watch = nil
        pet.updateBubble()
    }
}
