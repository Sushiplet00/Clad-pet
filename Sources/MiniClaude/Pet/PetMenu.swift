import Cocoa
import ServiceManagement

extension Pet {
    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with e: NSEvent) {
        if sleepMode { wakeUp(); justWoke = true; return }    // el clic izquierdo lo despierta
        let m = NSEvent.mouseLocation
        dragOffset = CGPoint(x: m.x - center.x, y: m.y - center.y)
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
            if !trashed.isEmpty { msg += "\nSi te arrepientes: clic derecho → Sacar de la papelera." }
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
        say("¡buenos días!", 1.5)
    }

    @objc func toggleSleep() { if sleepMode { wakeUp() } else { goToSleep() } }

    override func mouseUp(with e: NSEvent) {
        if justWoke { justWoke = false; return }
        mood = .happy; until = CACurrentMediaTime() + 1.5; hopV = 5
        say(dragged ? "wiii" : "♥", 1.5)
        clamp()
    }

    override func rightMouseDown(with e: NSEvent) {
        let menu = NSMenu()
        let ask = NSMenuItem(title: "Preguntar a Claude (Haiku)…", action: #selector(openChat), keyEquivalent: "")
        ask.target = self
        menu.addItem(ask)
        menu.autoenablesItems = false
        let find = NSMenuItem(title: "Buscar un archivo… 🔍", action: #selector(searchFromMenu), keyEquivalent: "")
        find.target = self
        menu.addItem(find)
        let findIn = NSMenuItem(title: "Buscar por contenido… 🔎", action: #selector(contentSearchFromMenu), keyEquivalent: "")
        findIn.target = self
        menu.addItem(findIn)
        menu.addItem(musicMenu())
        let mailItem = NSMenuItem(title: "Organizar correos ✉️", action: #selector(mailFromMenu), keyEquivalent: "")
        mailItem.target = self; mailItem.isEnabled = mood != .clean
        menu.addItem(mailItem)
        let mailUndo = NSMenuItem(title: "Deshacer orden de correos", action: #selector(mailUndoFromMenu), keyEquivalent: "")
        mailUndo.target = self; mailUndo.isEnabled = MailOrganize.canUndo && mood != .clean
        menu.addItem(mailUndo)
        let today = NSMenuItem(title: "Resumen del día ☀️", action: #selector(summaryFromMenu(_:)), keyEquivalent: "")
        today.target = self; today.tag = 1
        menu.addItem(today)
        let week = NSMenuItem(title: "Resumen de la semana", action: #selector(summaryFromMenu(_:)), keyEquivalent: "")
        week.target = self; week.tag = 7
        menu.addItem(week)
        let notes = NSMenuItem(title: "Buscar en Notas… 📝", action: #selector(notesFromMenu), keyEquivalent: "")
        notes.target = self
        menu.addItem(notes)
        let tidy = NSMenuItem(title: "Ordenar escritorio 🧹", action: #selector(tidyFromMenu), keyEquivalent: "")
        tidy.target = self; tidy.isEnabled = mood != .clean
        menu.addItem(tidy)
        let undo = NSMenuItem(title: "Deshacer último orden", action: #selector(undoFromMenu), keyEquivalent: "")
        undo.target = self; undo.isEnabled = Tidy.canUndo && mood != .clean
        menu.addItem(undo)
        let paint = NSMenuItem(title: "Colorear carpetas 🎨", action: #selector(paintFromMenu), keyEquivalent: "")
        paint.target = self; paint.isEnabled = mood != .clean
        menu.addItem(paint)
        let unpaint = NSMenuItem(title: "Quitar colores", action: #selector(unpaintFromMenu), keyEquivalent: "")
        unpaint.target = self; unpaint.isEnabled = Paint.canUndo && mood != .clean
        menu.addItem(unpaint)
        let write = NSMenuItem(title: "Texto copiado ✍️", action: nil, keyEquivalent: "")
        let writeMenu = NSMenu()
        for (title, key) in [("Corregir", "fix"), ("Más formal", "formal"), ("Más cercano", "casual"), ("Más corto", "shorter")] {
            let it = NSMenuItem(title: title, action: #selector(writeFromMenu(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = key
            writeMenu.addItem(it)
        }
        writeMenu.addItem(.separator())
        let draft = NSMenuItem(title: "Redactar algo nuevo…", action: #selector(writeFromMenu(_:)), keyEquivalent: "")
        draft.target = self; draft.representedObject = "draft"
        writeMenu.addItem(draft)
        write.submenu = writeMenu
        menu.addItem(write)
        let web = NSMenuItem(title: "Resumir una web 📰", action: #selector(webFromMenu), keyEquivalent: "")
        web.target = self
        menu.addItem(web)
        let org = NSMenuItem(title: "Organizar 🗂️", action: nil, keyEquivalent: "")
        let orgMenu = NSMenu()
        orgMenu.autoenablesItems = false
        for (title, key) in [("Escritorio por proyecto", "desk-p"), ("Descargas por proyecto", "down-p"),
                             ("Escritorio por fecha", "desk-d"), ("Descargas por fecha", "down-d")] {
            let it = NSMenuItem(title: title, action: #selector(organizeFromMenu(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = key; it.isEnabled = mood != .clean
            orgMenu.addItem(it)
        }
        orgMenu.addItem(.separator())
        let orgUndo = NSMenuItem(title: "Deshacer organización", action: #selector(organizeUndoFromMenu), keyEquivalent: "")
        orgUndo.target = self; orgUndo.isEnabled = Organize.canUndo && mood != .clean
        orgMenu.addItem(orgUndo)
        org.submenu = orgMenu
        menu.addItem(org)
        let unused = NSMenuItem(title: "Sugerir papelera (sin usar hace +\(Unused.days) días) 🗑️", action: #selector(unusedFromMenu), keyEquivalent: "")
        unused.target = self; unused.isEnabled = mood != .clean
        menu.addItem(unused)
        let sd = NSMenuItem(title: "Mandar pesados a la SD (más de \(Offload.human(Offload.threshold))) 💾", action: #selector(offloadFromMenu), keyEquivalent: "")
        sd.target = self; sd.isEnabled = mood != .clean
        menu.addItem(sd)
        let sizeItem = NSMenuItem(title: "Tamaño mínimo para la SD", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for v in Offload.presets {
            let it = NSMenuItem(title: "Más de " + Offload.human(v), action: #selector(setThreshold(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = NSNumber(value: v); it.state = v == Offload.threshold ? .on : .off
            sizeMenu.addItem(it)
        }
        sizeMenu.addItem(.separator())
        let custom = NSMenuItem(title: Offload.presets.contains(Offload.threshold) ? "Otro tamaño…" : "Otro tamaño… (\(Offload.human(Offload.threshold)))",
                                action: #selector(customThreshold), keyEquivalent: "")
        custom.target = self; custom.state = Offload.presets.contains(Offload.threshold) ? .off : .on
        sizeMenu.addItem(custom)
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)
        let sdBack = NSMenuItem(title: "Traer de vuelta de la SD", action: #selector(offloadUndoFromMenu), keyEquivalent: "")
        sdBack.target = self; sdBack.isEnabled = Offload.canUndo && mood != .clean
        menu.addItem(sdBack)
        if !lastTrashed.isEmpty {
            let back = NSMenuItem(title: "Sacar de la papelera (\(lastTrashed.count))", action: #selector(restoreTrash), keyEquivalent: "")
            back.target = self
            menu.addItem(back)
        }
        let cache = NSMenuItem(title: "Limpiar caché 🧽", action: #selector(cacheFromMenu), keyEquivalent: "")
        cache.target = self; cache.isEnabled = mood != .clean
        menu.addItem(cache)
        menu.addItem(.separator())
        let sleep = NSMenuItem(title: sleepMode ? "Despertar ☀️" : "Dormir 😴", action: #selector(toggleSleep), keyEquivalent: "")
        sleep.target = self; sleep.isEnabled = mood != .clean
        menu.addItem(sleep)
        menu.addItem(.separator())
        let ai = NSMenuItem(title: "Usar IA (Claude)", action: #selector(toggleAI), keyEquivalent: "")
        ai.target = self; ai.state = aiEnabled ? .on : .off
        menu.addItem(ai)
        let login = NSMenuItem(title: "Abrir al iniciar sesión", action: #selector(toggleLoginItem), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        login.isEnabled = Bundle.main.bundleURL.pathExtension == "app"
        menu.addItem(login)
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        menuOpen = true                                 // el menú bloquea hasta que eliges o lo cierras
        NSMenu.popUpContextMenu(menu, with: e, for: self)
        menuOpen = false
    }

    @objc func mailFromMenu() {
        openChat()
        chat.append("Tú", "✉️ Organizar correos", .secondaryLabelColor)
        chat.proposeMail()
    }

    @objc func mailUndoFromMenu() {
        openChat()
        startMailUndo { [weak self] in self?.report($0) }
    }

    @objc func summaryFromMenu(_ sender: NSMenuItem) {
        openChat()
        chat.append("Tú", sender.tag == 1 ? "☀️ Resumen del día" : "☀️ Resumen de la semana", .secondaryLabelColor)
        chat.summarizeDay(sender.tag)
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
        if chat.panel.isVisible { chat.append("Mini Claude", msg, orange) }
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
            chat.append("Mini Claude", "Pega el link de la página (o copia el link antes de elegir la opción) y presiona Enter.", orange)
        }
    }

    @objc func writeFromMenu(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        openChat()
        if key == "draft" {
            chat.input.stringValue = "redacta un correo para "
            chat.input.currentEditor()?.selectedRange = NSRange(location: 23, length: 0)
            return
        }
        let op: Writing.Op = ["fix": .fix, "formal": .formal, "casual": .casual, "shorter": .shorter][key]!
        chat.append("Tú", "✍️ \(sender.title) el texto copiado", .secondaryLabelColor)
        chat.runWriting(op, inline: nil)
    }

    @objc func organizeFromMenu(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        openChat()
        chat.append("Tú", "🗂️ Organizar \(sender.title.lowercased())", .secondaryLabelColor)
        chat.proposeOrganize(key.hasPrefix("desk") ? Organize.roots[0] : Organize.roots[1], mode: key.hasSuffix("-d") ? .date : .project)
    }

    @objc func organizeUndoFromMenu() { openChat(); chat.append("Mini Claude", chat.undoOrganize(), orange) }

    @objc func unusedFromMenu() { openChat(); chat.proposeUnused() }

    @objc func toggleAI() {
        aiEnabled.toggle()
        say(aiEnabled ? "IA encendida 🧠" : "IA apagada", 2)
    }

    @objc func setThreshold(_ sender: NSMenuItem) {
        guard let v = (sender.representedObject as? NSNumber)?.int64Value else { return }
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
    @objc func offloadUndoFromMenu() { openChat(); chat.append("Mini Claude", "Voy a buscar tus archivos a la tarjeta 📦", orange)
        startOffloadUndo { [weak self] in self?.report($0) } }

    @objc func openChat() {
        chat.show(near: center)
        mood = .happy; until = CACurrentMediaTime() + 1.2; hopV = 4
    }
}
