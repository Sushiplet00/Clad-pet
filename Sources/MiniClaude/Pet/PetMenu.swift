import Cocoa
import ServiceManagement

extension Pet {
    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with e: NSEvent) {
        if sleepMode { wakeUp(); justWoke = true; return }    // el clic izquierdo lo despierta
        let m = NSEvent.mouseLocation
        dragOffset = CGPoint(x: m.x - center.x, y: m.y - center.y)
        // Si estaba trabajando, lo puedes mover, pero al soltarlo sigue: antes perdía la tarea a medias
        // (la escoba quedaba sin terminar, no llegaba el "¡Listo!" y no se guardaba el registro para deshacer)
        if mood == .clean { grabbedWhileWorking = true }
        dragged = false; mood = .held; say("!", 30)
    }

    override func mouseDragged(with e: NSEvent) {
        if justWoke { return }
        let m = NSEvent.mouseLocation
        dragged = true
        center = CGPoint(x: m.x - dragOffset.x, y: m.y - dragOffset.y)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !sleepMode, mood != .clean, mood != .held else { return [] }
        say("¡dámelo!", 2); hopV = 3
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        (sleepMode || mood == .clean) ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = (sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                    options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        guard !urls.isEmpty else { return false }
        DispatchQueue.main.async { self.askWhatToDo(urls) }
        return true
    }

    /// "¿Qué hago con esto?": ordenar, papelera o nada
    func askWhatToDo(_ urls: [URL]) {
        catching = false
        lastInteraction = CACurrentMediaTime()
        say("¿qué hago con esto?", 30)
        let menu = NSMenu()
        menu.autoenablesItems = false
        let head = NSMenuItem(title: Dropped.label(urls), action: nil, keyEquivalent: "")
        head.isEnabled = false
        menu.addItem(head)
        menu.addItem(.separator())
        let folders = urls.filter { Dropped.isFolder($0) && !Dropped.isProtected($0) || $0.standardizedFileURL.path == Tidy.desktop.standardizedFileURL.path }
        let tidy = NSMenuItem(title: "Ordenar por tipo 🧹", action: #selector(dropTidy(_:)), keyEquivalent: "")
        tidy.target = self; tidy.representedObject = folders; tidy.isEnabled = !folders.isEmpty
        if folders.isEmpty { tidy.toolTip = "Solo puedo ordenar carpetas" }
        menu.addItem(tidy)
        let trashable = urls.filter { !Dropped.isProtected($0) }
        let trash = NSMenuItem(title: "Mandar a la papelera 🗑️", action: #selector(dropTrash(_:)), keyEquivalent: "")
        trash.target = self; trash.representedObject = trashable; trash.isEnabled = !trashable.isEmpty
        menu.addItem(trash)
        if trashable.count < urls.count {
            let warn = NSMenuItem(title: "(no toco carpetas del sistema ni tus carpetas principales)", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }
        menu.addItem(.separator())
        let cancel = NSMenuItem(title: "Nada, déjalo", action: #selector(dropCancel), keyEquivalent: "")
        cancel.target = self
        menu.addItem(cancel)
        menuOpen = true
        NSApp.activate(ignoringOtherApps: true)
        menu.popUp(positioning: nil, at: NSPoint(x: W * 0.75, y: H * 0.45), in: self)
        menuOpen = false
        if bubble == "¿qué hago con esto?" { bubble = nil }
    }

    @objc func dropCancel() { say("ok 👍", 1.2) }

    @objc func dropTidy(_ sender: NSMenuItem) {
        guard let folders = sender.representedObject as? [URL], !folders.isEmpty else { return }
        startTidy(in: folders) { [weak self] in self?.report($0) }
    }

    @objc func dropTrash(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL], !urls.isEmpty else { return }
        startTrash(urls) { [weak self] in self?.report($0) }
    }

    /// Los tira a la papelera uno por uno (se pueden recuperar)
    func startTrash(_ urls: [URL], done: @escaping (String) -> Void) {
        if sleepMode { done("Estoy durmiendo 😴"); return }
        guard mood != .clean else { return }
        var trashed: [(URL, URL)] = [], failed: [String] = []
        workQueue = urls.map { u in { [unowned self] in
            var out: NSURL?
            do { try FileManager.default.trashItem(at: u, resultingItemURL: &out)
                 trashed.append((u, (out as URL?) ?? u)); self.hopV = 2 }
            catch { failed.append(u.lastPathComponent) }
        } }
        onWorkFinished = { [unowned self] now in
            self.lastTrashed = trashed
            var msg = "🗑️ Mandé a la papelera: " + trashed.map { $0.0.lastPathComponent }.prefix(8).joined(separator: ", ")
                + (trashed.count > 8 ? " y \(trashed.count - 8) más." : ".")
            if !failed.isEmpty { msg += "\nNo pude con: " + failed.joined(separator: ", ") + " (puede que estén en uso o sin permiso)." }
            if !trashed.isEmpty { msg += "\nSi te arrepientes: clic derecho → Archivos → Deshacer → Sacar de la papelera." }
            self.mood = .happy; self.until = now + 1.5; self.hopV = 5
            self.say(trashed.isEmpty ? "?" : "✨", 2)
            done(msg)
        }
        startWork(.trash, steps: urls.count)
        tidyUntil = max(tidyUntil, CACurrentMediaTime() + 2.5)
        say("🗑️", 1.5)
    }

    @objc func restoreTrash() {
        let fm = FileManager.default
        var ok = 0, failed = 0
        for (from, to) in lastTrashed {
            if fm.fileExists(atPath: to.path) && !fm.fileExists(atPath: from.path),
               (try? fm.moveItem(at: to, to: from)) != nil { ok += 1 } else { failed += 1 }
        }
        lastTrashed = []
        hopV = 4; say("↩️", 1.5)
        report("Saqué \(ok) de la papelera y los devolví a su lugar." + (failed > 0 ? " \(failed) ya no estaban en la papelera." : ""))
    }

    func goToSleep() {
        defer { onSleepChange?(true) }
        if dictation.listening { dictation.finish("Me detuve porque me mandaste a dormir.") }
        sleepMode = true
        sleepStart = CACurrentMediaTime()
        if mood == .chase || mood == .scared || mood == .happy || mood == .watch { mood = .lounge; activity = .nap }
        say("buenas noches 🌙", 1.5)
    }

    func wakeUp() {
        defer { onSleepChange?(false) }
        sleepMode = false
        let now = CACurrentMediaTime()
        mood = .happy; until = now + 1.5; hopV = 5
        lastInteraction = now
        say(Profile.firstName.map { "¡buenos días, \($0)!" } ?? "¡buenos días!", 1.5)
    }

    @objc func toggleSleep() { if sleepMode { wakeUp() } else { goToSleep() } }

    override func mouseUp(with e: NSEvent) {
        if justWoke { justWoke = false; return }
        if prank != nil {                             // en plena travesura: si está en el aire, abre el paracaídas
            prankReleased()
            if prank != nil { mood = .lounge; return }
        }
        if grabbedWhileWorking {
            grabbedWhileWorking = false
            clamp()
            mood = .clean; tidyOrigin = center; hopV = 3
            say(dragged ? "wiii" : "¡trabajando!", 1.2)
            if !dragged && dictation.listening { dictation.stop() }
            return
        }
        mood = .happy; until = CACurrentMediaTime() + 1.5; hopV = 5
        say(dragged ? "wiii" : "♥", 1.5)
        clamp()
        if !dragged && dictation.listening { dictation.stop(); return }     // un clic sobre él corta el dictado
        if !dragged { sense.clicked() }               // si mostraba 💡, te ofrece lo que tenía
    }

    /// Clic derecho: el menú radial (burbujas que salen de Mini Claude). Las acciones son las mismas de siempre.
    override func rightMouseDown(with e: NSEvent) { radial.toggle() }

    @objc func mailFromMenu() {
        openChat()
        chat.append("Tú", "✉️ Organizar correos", .secondaryLabelColor)
        chat.proposeMail()
    }

    @objc func mailUndoFromMenu() {
        openChat()
        startMailUndo { [weak self] in self?.report($0) }
    }

    func summaryFromMenu(days: Int) {
        openChat()
        chat.append("Tú", days == 1 ? "☀️ Resumen del día" : "☀️ Resumen de la semana", .secondaryLabelColor)
        chat.summarizeDay(days)
    }

    @objc func notesFromMenu() {
        openChat()
        let s = "¿qué anoté sobre "
        chat.input.stringValue = s
        chat.input.currentEditor()?.selectedRange = NSRange(location: (s as NSString).length, length: 0)
    }

    @objc func contentSearchFromMenu() {
        openChat()
        let s = "busca el archivo donde hablaba de "
        chat.input.stringValue = s
        chat.input.currentEditor()?.selectedRange = NSRange(location: (s as NSString).length, length: 0)
    }

    @objc func searchFromMenu() {
        openChat()
        chat.input.stringValue = "busca "
        chat.input.currentEditor()?.selectedRange = NSRange(location: 6, length: 0)
    }

    /// Si el chat está abierto, el resumen aparece ahí
    func report(_ msg: String) {
        if chat.panel.isVisible { chat.append("Clad", msg, orange) }
    }

    @objc func tidyFromMenu() { startTidy { [weak self] in self?.report($0) } }
    @objc func undoFromMenu() { report(undoTidy()) }
    @objc func paintFromMenu() { startPaint { [weak self] in self?.report($0) } }
    @objc func unpaintFromMenu() { report(undoPaint()) }

    /// Si copiaste un link, lo resume al tiro; si no, te pide que lo pegues
    @objc func webFromMenu() {
        openChat()
        if let s = NSPasteboard.general.string(forType: .string), let u = WebPage.firstURL(in: s) {
            chat.input.stringValue = "resume " + u.absoluteString
            chat.send()
        } else {
            chat.input.stringValue = "resume "
            chat.input.currentEditor()?.selectedRange = NSRange(location: 7, length: 0)
            chat.append("Clad", "Pega el link de la página (o copia el link antes de elegir la opción) y presiona Enter.", orange)
        }
    }

    /// key: fix, formal, casual, shorter o draft; title: cómo se nombra en el chat ("Corregir")
    func writeFromMenu(_ key: String, title: String) {
        openChat()
        if key == "draft" {
            chat.input.stringValue = "redacta un correo para "
            chat.input.currentEditor()?.selectedRange = NSRange(location: 23, length: 0)
            return
        }
        let op: Writing.Op = ["fix": .fix, "formal": .formal, "casual": .casual, "shorter": .shorter][key]!
        chat.append("Tú", "✍️ \(title) el texto copiado", .secondaryLabelColor)
        chat.runWriting(op, inline: nil)
    }

    /// key: desk-p, down-p, desk-d o down-d
    func organizeFromMenu(_ key: String, title: String) {
        openChat()
        chat.append("Tú", "🗂️ Organizar \(title.lowercased())", .secondaryLabelColor)
        chat.proposeOrganize(key.hasPrefix("desk") ? Organize.roots[0] : Organize.roots[1], mode: key.hasSuffix("-d") ? .date : .project)
    }

    @objc func organizeUndoFromMenu() { openChat(); chat.append("Clad", chat.undoOrganize(), orange) }

    @objc func unusedFromMenu() { openChat(); chat.proposeUnused() }


    /// Elegir quién responde (Ajustes → IA). nil = sin IA. Ollama pide elegir un modelo; si cancelas, no cambia nada.
    func chooseAI(_ choice: AIProvider?) {
        guard let c = choice else { aiEnabled = false; afterAIChange(); return }
        func use() { AI.provider = c; aiEnabled = true; afterAIChange() }
        switch c {
        case .claudeCode, .apple:
            use()
        case .ollama:
            AI.ollamaModels { names in
                guard !names.isEmpty else {
                    self.aiAlert("No encuentro Ollama",
                        "Ollama corre modelos de IA en tu Mac, gratis y sin internet. No hay que iniciar sesión.\n\n"
                        + "1. Descárgalo de ollama.com y ábrelo.\n2. En la Terminal: ollama pull llama3.2\n3. Vuelve a elegir esta opción.\n\n"
                        + "Ojo: un modelo local entiende peor los pedidos que Claude y ocupa unos GB de disco. En un Mac con poca memoria va lento.")
                    return
                }
                guard let m = self.pick("¿Qué modelo de Ollama uso?", names, current: AI.ollamaModel) else { return }
                AI.ollamaModel = m; use()
            }
        }
    }

    func afterAIChange() {
        chat.updateTitle()
        guard chat.aiOn else {
            say("⚙️ sin IA", 1.5)
            report("Modo sin IA: no uso internet ni ninguna IA. Entiendo pedidos concretos (escribe \"ayuda\" para verlos).")
            return
        }
        say("🧠 " + AI.who(), 1.5)
        var msg = "Ahora responde \(AI.provider.title). Lo que me preguntes va a \(AI.destination)."
        if !AI.isClaude { msg += " Es gratis, pero entiende y sabe menos que Claude, y el chat no recuerda la conversación." }
        report(msg)
    }

    func aiAlert(_ title: String, _ text: String) {
        let a = NSAlert(); a.messageText = title; a.informativeText = text
        NSApp.activate(ignoringOtherApps: true); a.runModal()
    }

    func pick(_ title: String, _ options: [String], current: String?) -> String? {
        if options.count == 1 { return options[0] }
        let a = NSAlert(); a.messageText = title
        let pop = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        pop.addItems(withTitles: options)
        if let c = current, options.contains(c) { pop.selectItem(withTitle: c) }
        a.accessoryView = pop
        a.addButton(withTitle: "Usar"); a.addButton(withTitle: "Cancelar")
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal() == .alertFirstButtonReturn ? pop.titleOfSelectedItem : nil
    }

    func openProfile() { ProfileWindow.shared.show(pet: self, firstRun: false) }

    func setThreshold(_ v: Int64) {
        Offload.threshold = v
        say("> " + Offload.human(v), 1.5)
    }

    @objc func customThreshold() {
        let a = NSAlert()
        a.messageText = "¿Desde qué tamaño mando archivos a la SD?"
        a.informativeText = "Escribe un número en MB (por ejemplo 300) o con GB (por ejemplo 1,5 GB)."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.stringValue = Offload.threshold >= 1_000_000_000 && Offload.threshold % 1_000_000_000 == 0
            ? "\(Offload.threshold / 1_000_000_000) GB" : "\(Offload.threshold / 1_000_000) MB"
        a.accessoryView = field
        a.addButton(withTitle: "Guardar"); a.addButton(withTitle: "Cancelar")
        NSApp.activate(ignoringOtherApps: true)
        a.window.initialFirstResponder = field
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let t = field.stringValue.trimmingCharacters(in: .whitespaces)
        let v = Offload.parseThreshold(t) ?? Double(t.replacingOccurrences(of: ",", with: ".")).map { Int64($0 * 1_000_000) }
        guard let v = v, v >= 1_000_000 else { NSSound.beep(); return }
        Offload.threshold = v
        say("> " + Offload.human(v), 1.5)
    }

    @objc func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister(); say("ok, no me abro solo", 2)
            } else {
                try SMAppService.mainApp.register(); say("¡me abro al encender! ☀️", 2)
            }
        } catch {
            say("?", 1.5)
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
    }

    @objc func cacheFromMenu() { openChat(); chat.proposeCacheClean() }

    @objc func offloadFromMenu() { openChat(); chat.proposeOffload("") }
    @objc func offloadUndoFromMenu() { openChat(); chat.append("Clad", "Voy a buscar tus archivos a la tarjeta 📦", orange)
        startOffloadUndo { [weak self] in self?.report($0) } }

    @objc func openChat() {
        chat.show(near: center)
        mood = .happy; until = CACurrentMediaTime() + 1.2; hopV = 4
    }
}
