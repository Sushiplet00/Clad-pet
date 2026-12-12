import Cocoa

// MARK: - "Lo último que hice": todo lo que Clad hizo con tus archivos, tus correos y tu calendario, con un botón para
// deshacer cada cosa. Es el único lugar del deshacer en el menú (antes había además dos en Mi día).

final class HistoryWindow: NSObject, NSWindowDelegate {
    static let shared = HistoryWindow()

    let panel: NSPanel
    let intro = NSTextField(wrappingLabelWithString: "")
    let status = NSTextField(wrappingLabelWithString: "")
    let scroll = NSScrollView()
    let doc = FlippedView(frame: .zero)
    var shown: [HistoryEntry] = []
    weak var pet: Pet?
    var observer: NSObjectProtocol?

    static let dates: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_CL")
        f.dateStyle = .short; f.timeStyle = .short
        f.doesRelativeDateFormatting = true                 // "hoy, 10:42", "ayer, 18:05"
        return f
    }()

    override init() {
        let w: CGFloat = 580, h: CGFloat = 500
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.titled, .closable, .resizable],
                        backing: .buffered, defer: false)
        panel.title = "Lo último que hice"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 460, height: 320)
        super.init()
        panel.delegate = self

        let content = panel.contentView!
        intro.font = .systemFont(ofSize: 12)
        intro.stringValue = "Cada fila es algo que hice con tus archivos, lo más nuevo arriba. «Deshacer» devuelve cada archivo a donde estaba, "
            + "salvo que lo hayas movido o borrado después (esos no los toco). Los correos y el calendario van arriba, cuando hay algo que deshacer."
        intro.frame = NSRect(x: 16, y: h - 62, width: w - 32, height: 50)
        intro.autoresizingMask = [.width, .minYMargin]
        content.addSubview(intro)

        scroll.frame = NSRect(x: 0, y: 56, width: w, height: h - 56 - 70)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        doc.autoresizingMask = [.width]
        scroll.documentView = doc
        content.addSubview(scroll)

        status.font = .systemFont(ofSize: 11.5)
        status.textColor = .secondaryLabelColor
        status.frame = NSRect(x: 16, y: 10, width: w - 140, height: 38)
        status.autoresizingMask = [.width, .maxYMargin]
        content.addSubview(status)
        let close = NSButton(title: "Cerrar", target: self, action: #selector(closeWindow))
        close.bezelStyle = .rounded
        close.keyEquivalent = "\u{1b}"
        close.frame = NSRect(x: w - 112, y: 14, width: 96, height: 28)
        close.autoresizingMask = [.minXMargin, .maxYMargin]
        content.addSubview(close)

        observer = NotificationCenter.default.addObserver(forName: History.changed, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.panel.isVisible else { return }
            self.rebuild()
        }
    }

    func show(pet: Pet) {
        self.pet = pet
        status.stringValue = ""
        rebuild()
        if !panel.isVisible { panel.center() }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc func closeWindow() { panel.close() }

    // MARK: Filas

    /// Correos y calendario: no están en History (tienen su propia pila), así que van como filas fijas arriba
    var others: [(title: String, detail: String, button: String, undo: (Pet, @escaping (String) -> Void) -> Void)] {
        var out: [(title: String, detail: String, button: String, undo: (Pet, @escaping (String) -> Void) -> Void)] = []
        if MailOrganize.canUndo {
            out.append(("Ordené tus correos", "Devuelve a la bandeja de entrada el último orden (uno por vez)", "Deshacer",
                        { p, done in p.startMailUndo(done: done) }))
        }
        if Agenda.canUndo {
            out.append(("Agregué eventos al calendario", "Quita la última tanda; los que cambiaste se quedan", "Quitar",
                        { p, done in p.startAgendaUndo(done: done) }))
        }
        return out
    }

    func rebuild() {
        doc.subviews.forEach { $0.removeFromSuperview() }
        shown = History.entries.reversed()
        let width = scroll.contentSize.width
        let rowH: CGFloat = 62
        let extra = others
        let top = CGFloat(extra.count) * rowH
        doc.frame = NSRect(x: 0, y: 0, width: width, height: max(top + rowH * CGFloat(shown.count) + 8, scroll.contentSize.height))
        for (i, o) in extra.enumerated() {
            let y = 6 + CGFloat(i) * rowH
            let title = NSTextField(labelWithString: o.title)
            title.font = .systemFont(ofSize: 13, weight: .semibold)
            title.frame = NSRect(x: 16, y: y, width: width - 200, height: 18)
            title.autoresizingMask = [.width]
            doc.addSubview(title)
            let detail = NSTextField(labelWithString: o.detail)
            detail.font = .systemFont(ofSize: 11); detail.textColor = .secondaryLabelColor
            detail.lineBreakMode = .byTruncatingTail
            detail.frame = NSRect(x: 16, y: y + 19, width: width - 200, height: 16)
            detail.autoresizingMask = [.width]
            doc.addSubview(detail)
            let b = NSButton(title: o.button, target: self, action: #selector(undoOther(_:)))
            b.bezelStyle = .rounded; b.controlSize = .small; b.tag = i
            b.frame = NSRect(x: width - 114, y: y + 8, width: 96, height: 24)
            b.autoresizingMask = [.minXMargin]
            doc.addSubview(b)
            let line = NSBox(frame: NSRect(x: 16, y: y + rowH - 5, width: width - 32, height: 1))
            line.boxType = .separator
            line.autoresizingMask = [.width]
            doc.addSubview(line)
        }
        if shown.isEmpty && extra.isEmpty {
            let l = NSTextField(labelWithString: "Todavía no he movido, pintado ni tirado nada a la papelera.")
            l.textColor = .tertiaryLabelColor
            l.frame = NSRect(x: 16, y: 16, width: width - 32, height: 18)
            doc.addSubview(l)
            return
        }
        for (i, e) in shown.enumerated() {
            let y = top + 6 + CGFloat(i) * rowH
            let title = NSTextField(labelWithString: e.title)
            title.font = .systemFont(ofSize: 13, weight: .semibold)
            title.textColor = e.undone ? .secondaryLabelColor : .labelColor
            title.lineBreakMode = .byTruncatingTail
            title.frame = NSRect(x: 16, y: y, width: width - 200, height: 18)
            title.autoresizingMask = [.width]
            doc.addSubview(title)

            let detail = NSTextField(labelWithString: HistoryWindow.dates.string(from: e.date) + " · " + summary(e))
            detail.font = .systemFont(ofSize: 11); detail.textColor = .secondaryLabelColor
            detail.lineBreakMode = .byTruncatingTail
            detail.frame = NSRect(x: 16, y: y + 19, width: width - 200, height: 16)
            detail.autoresizingMask = [.width]
            detail.toolTip = detail.stringValue
            doc.addSubview(detail)

            let state = e.undone ? "Deshecho " + HistoryWindow.dates.string(from: e.undoneAt!).lowercased() + (e.note.map { " · " + $0 } ?? "")
                                 : (e.note ?? (e.kind == .sd ? "Para traerlos necesito la tarjeta conectada" : ""))
            if !state.isEmpty {
                let s = NSTextField(labelWithString: state)
                s.font = .systemFont(ofSize: 11)
                s.textColor = e.undone ? .tertiaryLabelColor : (e.note != nil ? .systemOrange : .tertiaryLabelColor)
                s.lineBreakMode = .byTruncatingTail
                s.frame = NSRect(x: 16, y: y + 36, width: width - 200, height: 16)
                s.autoresizingMask = [.width]
                doc.addSubview(s)
            }

            let see = NSButton(title: "Ver", target: self, action: #selector(details(_:)))
            see.bezelStyle = .rounded; see.controlSize = .small; see.tag = i
            see.frame = NSRect(x: width - 176, y: y + 8, width: 56, height: 24)
            see.autoresizingMask = [.minXMargin]
            doc.addSubview(see)

            let undo = NSButton(title: e.undone ? "Deshecho" : (e.kind == .sd ? "Traer" : e.kind == .paint ? "Quitar" : "Deshacer"),
                                target: self, action: #selector(undo(_:)))
            undo.bezelStyle = .rounded; undo.controlSize = .small; undo.tag = i
            undo.isEnabled = !e.undone
            undo.frame = NSRect(x: width - 114, y: y + 8, width: 96, height: 24)
            undo.autoresizingMask = [.minXMargin]
            doc.addSubview(undo)

            let line = NSBox(frame: NSRect(x: 16, y: y + rowH - 5, width: width - 32, height: 1))
            line.boxType = .separator
            line.autoresizingMask = [.width]
            doc.addSubview(line)
        }
    }

    /// "12 archivo(s) · a Escritorio/Imágenes, Escritorio/Documentos y 2 más"
    func summary(_ e: HistoryEntry) -> String {
        switch e.kind {
        case .paint: return "\(e.tags.count) carpeta(s) con color"
        case .trash: return "\(e.moves.count) en la papelera"
        case .sd: return "\(e.moves.count) archivo(s) en la tarjeta"
        case .tidy, .organize, .rules:
            var dirs: [String] = []
            for m in e.moves {
                let d = FileSearch.pretty(URL(fileURLWithPath: m.to).deletingLastPathComponent())
                if !dirs.contains(d) { dirs.append(d) }
            }
            let list = dirs.prefix(2).joined(separator: ", ") + (dirs.count > 2 ? " y \(dirs.count - 2) más" : "")
            return "\(e.moves.count) archivo(s) · a \(list)"
        }
    }

    @objc func undoOther(_ b: NSButton) {
        let list = others
        guard list.indices.contains(b.tag), let pet else { return }
        b.isEnabled = false
        status.stringValue = "Deshaciendo…"
        list[b.tag].undo(pet) { [weak self] msg in
            self?.status.stringValue = msg
            self?.rebuild()
            pet.report(msg)
        }
    }

    @objc func undo(_ b: NSButton) {
        guard shown.indices.contains(b.tag), let pet else { return }
        let e = shown[b.tag]
        b.isEnabled = false
        status.stringValue = e.kind == .sd ? "Voy a buscarlos a la tarjeta 📦…" : "Deshaciendo…"
        pet.undoHistory(e.id) { [weak self] msg in
            self?.status.stringValue = msg
            self?.rebuild()
            pet.report(msg)
        }
    }

    /// La lista de archivos de una fila, con opción de mostrarlos en el Finder
    @objc func details(_ b: NSButton) {
        guard shown.indices.contains(b.tag) else { return }
        let e = shown[b.tag]
        var lines: [String] = []
        if e.kind == .paint {
            lines = e.tags.map { "📁 " + URL(fileURLWithPath: $0.path).lastPathComponent }
        } else {
            lines = e.moves.map { m in
                let name = URL(fileURLWithPath: m.from).lastPathComponent
                let from = FileSearch.pretty(URL(fileURLWithPath: m.from).deletingLastPathComponent())
                let to = e.kind == .trash ? "papelera" : e.kind == .sd ? "tarjeta" : FileSearch.pretty(URL(fileURLWithPath: m.to).deletingLastPathComponent())
                return "\(name): \(from) → \(to)"
            }
        }
        let a = NSAlert()
        a.messageText = e.title
        a.informativeText = lines.prefix(25).joined(separator: "\n") + (lines.count > 25 ? "\n…y \(lines.count - 25) más" : "")
        a.addButton(withTitle: "Listo")
        let existing = (e.kind == .paint ? e.tags.map { $0.path } : e.moves.map { e.undone ? $0.from : $0.to })
            .filter { FileManager.default.fileExists(atPath: $0) }.prefix(30).map { URL(fileURLWithPath: $0) }
        if !existing.isEmpty { a.addButton(withTitle: "Mostrar en el Finder") }
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.activateFileViewerSelecting(Array(existing)) }
    }
}

// MARK: - "Reglas y carpetas": dónde puede ordenar Clad y tus reglas en texto plano

final class RulesWindow: NSObject, NSWindowDelegate, NSTextViewDelegate {
    static let shared = RulesWindow()

    let panel: NSPanel
    let foldersStack = NSStackView()
    let addButton = NSButton(title: "Agregar carpeta…", target: nil, action: nil)
    let rulesScroll = NSScrollView()
    let rulesView = NSTextView(frame: NSRect(x: 0, y: 0, width: 470, height: 190))
    let parsedLabel = NSTextField(wrappingLabelWithString: "")
    var stack = NSStackView()
    var draftFolders: [URL] = []
    weak var pet: Pet?

    override init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 500, height: 640), styleMask: [.titled, .closable],
                        backing: .buffered, defer: false)
        panel.title = "Reglas y carpetas"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        super.init()
        panel.delegate = self
        build()
    }

    func section(_ title: String, _ note: String) -> NSView {
        let t = NSTextField(labelWithString: title)
        t.font = .boldSystemFont(ofSize: 12)
        let n = NSTextField(wrappingLabelWithString: note)
        n.font = .systemFont(ofSize: 11); n.textColor = .secondaryLabelColor
        let s = NSStackView(views: [t, n]); s.orientation = .vertical; s.alignment = .leading; s.spacing = 2
        n.widthAnchor.constraint(equalToConstant: 468).isActive = true
        return s
    }

    func build() {
        foldersStack.orientation = .vertical; foldersStack.alignment = .leading; foldersStack.spacing = 4
        addButton.target = self; addButton.action = #selector(addFolder)
        addButton.bezelStyle = .rounded
        let reset = NSButton(title: "Volver a Escritorio y Descargas", target: self, action: #selector(resetFolders))
        reset.bezelStyle = .rounded
        let folderButtons = NSStackView(views: [addButton, reset]); folderButtons.orientation = .horizontal

        rulesView.isRichText = false
        rulesView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        rulesView.isAutomaticQuoteSubstitutionEnabled = false
        rulesView.isAutomaticDashSubstitutionEnabled = false
        rulesView.isAutomaticTextReplacementEnabled = false
        rulesView.isAutomaticSpellingCorrectionEnabled = false
        rulesView.allowsUndo = true
        rulesView.isVerticallyResizable = true
        rulesView.autoresizingMask = [.width]
        rulesView.textContainer?.widthTracksTextView = true
        rulesView.textContainerInset = NSSize(width: 4, height: 6)
        rulesView.delegate = self
        rulesScroll.documentView = rulesView
        rulesScroll.hasVerticalScroller = true
        rulesScroll.borderType = .bezelBorder
        rulesScroll.heightAnchor.constraint(equalToConstant: 200).isActive = true

        parsedLabel.font = .systemFont(ofSize: 11)
        parsedLabel.textColor = .secondaryLabelColor

        let viewFile = NSButton(title: "Ver el archivo", target: self, action: #selector(revealFile))
        let test = NSButton(title: "Probar", target: self, action: #selector(test))
        let cancel = NSButton(title: "Cancelar", target: self, action: #selector(cancel))
        cancel.keyEquivalent = "\u{1b}"
        let save = NSButton(title: "Guardar", target: self, action: #selector(saveAndClose))
        save.keyEquivalent = "\r"; save.keyEquivalentModifierMask = [.command]       // ⌘↩: Enter solo hace un salto de línea en las reglas
        for b in [viewFile, test, cancel, save] { b.bezelStyle = .rounded }
        let spacer = NSView(); spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [viewFile, test, spacer, cancel, save]); buttons.orientation = .horizontal

        let views: [NSView] = [
            section("Carpetas vigiladas",
                    "Solo ordeno, organizo, aplico reglas y sugiero papelera con lo que está en estas carpetas "
                    + "(y sus subcarpetas). Fuera de ellas no muevo nada. Hasta \(Watched.maxFolders)."),
            foldersStack, folderButtons,
            section("Tus reglas",
                    "Una por línea, como «las facturas van a Documentos/Facturas» o «.dmg → Descargas/Instaladores». Van antes que "
                    + "cualquier otra forma de ordenar, la primera que calza gana, y las entiendo sin IA. Guardar: ⌘↩."),
            rulesScroll, parsedLabel, buttons]
        stack = NSStackView(views: views)
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        stack.setCustomSpacing(14, after: folderButtons)
        stack.setCustomSpacing(10, after: parsedLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = panel.contentView!
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor)])
        for v in [rulesScroll, parsedLabel, buttons, foldersStack] {
            v.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
        }
    }

    func show(pet: Pet) {
        self.pet = pet
        draftFolders = Watched.saved
        rulesView.string = Rules.text
        rebuildFolders()
        updateParsed()
        fit()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(rulesView)
    }

    func fit() {
        panel.layoutIfNeeded()
        guard let s = NSScreen.main?.visibleFrame else { return }
        let h = stack.fittingSize.height
        panel.setContentSize(NSSize(width: 500, height: max(h, 360)))
        panel.setFrameOrigin(NSPoint(x: s.midX - 250, y: s.midY - panel.frame.height / 2))
    }

    // MARK: Carpetas (siempre las eliges tú en el selector de macOS)

    func rebuildFolders() {
        foldersStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if draftFolders.isEmpty {
            let l = NSTextField(labelWithString: "Ninguna: no muevo nada en ningún lado")
            l.textColor = .systemOrange
            foldersStack.addArrangedSubview(l)
        }
        let fm = FileManager.default
        for (i, f) in draftFolders.enumerated() {
            let missing = !fm.fileExists(atPath: f.path)
            let l = NSTextField(labelWithString: "📁 " + FileSearch.pretty(f) + (missing ? "  (no está conectada ahora)" : ""))
            l.lineBreakMode = .byTruncatingMiddle
            l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            l.toolTip = f.path
            let b = NSButton(title: "Quitar", target: self, action: #selector(removeFolder(_:)))
            b.bezelStyle = .inline; b.controlSize = .small; b.tag = i
            let row = NSStackView(views: [l, b]); row.orientation = .horizontal; row.spacing = 6
            foldersStack.addArrangedSubview(row)
        }
        addButton.isEnabled = draftFolders.count < Watched.maxFolders
    }

    @objc func addFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = false
        p.canCreateDirectories = false
        p.message = "Elige una carpeta donde Clad pueda ordenar"
        p.directoryURL = Watched.home
        guard p.runModal() == .OK, let u = p.url?.standardizedFileURL else { return }
        if let problem = Watched.problem(with: u, current: draftFolders) {
            let a = NSAlert(); a.messageText = "Esa carpeta no"; a.informativeText = problem; a.runModal(); return
        }
        draftFolders.append(u)
        rebuildFolders(); fit()
    }

    @objc func removeFolder(_ b: NSButton) {
        if draftFolders.indices.contains(b.tag) { draftFolders.remove(at: b.tag) }
        rebuildFolders(); fit()
    }

    @objc func resetFolders() { draftFolders = Watched.defaults; rebuildFolders(); fit() }

    // MARK: Reglas

    func textDidChange(_ notification: Notification) { updateParsed() }

    /// Lo que entiendo de lo que escribiste, al tiro: cada regla traducida y cada línea que no entiendo
    func updateParsed() {
        let p = Rules.parse(rulesView.string)
        var lines: [String] = []
        if p.rules.isEmpty && p.problems.isEmpty { lines.append("Sin reglas todavía (las líneas con # no cuentan).") }
        for r in p.rules.prefix(8) {
            let what = (r.terms.map { "«\($0)…»" } + r.exts.sorted().map { ".\($0)" }).joined(separator: " o ")
            lines.append("✓ Línea \(r.line): \(what) → \(FileSearch.pretty(r.dest))" + (r.usable ? "" : "  (esa carpeta no existe: no la uso)"))
        }
        if p.rules.count > 8 { lines.append("…y \(p.rules.count - 8) reglas más.") }
        lines += p.problems.prefix(4).map { "✗ " + $0 }
        parsedLabel.stringValue = lines.joined(separator: "\n")
        parsedLabel.textColor = p.problems.isEmpty ? .secondaryLabelColor : .systemOrange
        if panel.isVisible { fit() }
    }

    /// Cuántos archivos sueltos de las carpetas vigiladas calzan con cada regla. No mueve nada.
    @objc func test() {
        let p = Rules.parse(rulesView.string)
        let files = draftFolders.flatMap { Organize.looseFiles(in: $0) }
        var counts = [Int](repeating: 0, count: p.rules.count)
        for f in files {
            if let i = p.rules.firstIndex(where: { $0.matches(f) && $0.usable }) { counts[i] += 1 }
        }
        let a = NSAlert()
        a.messageText = "Si aplicara tus reglas ahora"
        a.informativeText = p.rules.isEmpty ? "No hay reglas que probar."
            : zip(p.rules, counts).map { "Línea \($0.line) (\($0.label)): \($1) archivo(s)" }.joined(separator: "\n")
              + "\n\nRevisé \(files.count) archivo(s) sueltos de tus carpetas vigiladas. Esto no mueve nada."
        a.runModal()
    }

    @objc func revealFile() {
        if !FileManager.default.fileExists(atPath: Rules.url.path) { Rules.save(Rules.template) }
        NSWorkspace.shared.activateFileViewerSelecting([Rules.url])
    }

    @objc func cancel() { panel.orderOut(nil) }

    @objc func saveAndClose() {
        guard Rules.save(rulesView.string) else {
            let a = NSAlert(); a.messageText = "No pude guardar las reglas"; a.informativeText = Rules.url.path; a.runModal(); return
        }
        Watched.saved = draftFolders
        panel.orderOut(nil)
        let n = Rules.current.rules.count
        pet?.say("📏 ¡listo!", 1.5)
        pet?.report("Guardé \(n) regla(s). Vigilo: \(Organize.roots.isEmpty ? "ninguna carpeta" : Unused.rootNames)."
                    + (n > 0 ? " Para usarlas: «aplica mis reglas», o se aplican solas cuando ordeno u organizo." : ""))
    }
}
