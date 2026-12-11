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

    /// Un ítem del menú con esta mascota como destino
    func item(_ title: String, _ action: Selector?, tag: Int = 0, obj: Any? = nil, enabled: Bool = true, on: Bool = false) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        it.target = self; it.tag = tag; it.representedObject = obj; it.isEnabled = enabled; it.state = on ? .on : .off
        return it
    }

    func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let m = NSMenu(); m.autoenablesItems = false
        items.forEach { m.addItem($0) }
        it.submenu = m
        return it
    }

    /// Menú del clic derecho, agrupado por tema. Los "deshacer" solo aparecen cuando hay algo que deshacer.
    override func rightMouseDown(with e: NSEvent) {
        let menu = buildMenu()
        menuOpen = true                                 // el menú bloquea hasta que eliges o lo cierras
        NSMenu.popUpContextMenu(menu, with: e, for: self)
        menuOpen = false
    }

    func buildMenu() -> NSMenu {
        let free = mood != .clean                       // mientras barre o pinta no se empieza otra tarea
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(item("Preguntar a Claude…", #selector(openChat)))

        menu.addItem(submenu("Buscar 🔍", [
            item("Por nombre…", #selector(searchFromMenu)),
            item("Por contenido…", #selector(contentSearchFromMenu)),
            item("En Notas…", #selector(notesFromMenu))]))

        // Archivos: ordenar, organizar, colores, papelera, caché y sus "deshacer"
        var files: [NSMenuItem] = [
            item("Ordenar escritorio por tipo 🧹", #selector(tidyFromMenu), enabled: free),
            item("Escritorio por proyecto", #selector(organizeFromMenu(_:)), obj: "desk-p", enabled: free),
            item("Descargas por proyecto", #selector(organizeFromMenu(_:)), obj: "down-p", enabled: free),
            item("Escritorio por fecha", #selector(organizeFromMenu(_:)), obj: "desk-d", enabled: free),
            item("Descargas por fecha", #selector(organizeFromMenu(_:)), obj: "down-d", enabled: free),
            .separator(),
            item("Colorear carpetas 🎨", #selector(paintFromMenu), enabled: free),
            item("Sugerir papelera (sin usar +\(Unused.days) días) 🗑️", #selector(unusedFromMenu), enabled: free),
            item("Limpiar caché 🧽", #selector(cacheFromMenu), enabled: free)]
        var undos: [NSMenuItem] = []
        if Tidy.canUndo { undos.append(item("Deshacer orden por tipo", #selector(undoFromMenu), enabled: free)) }
        if Organize.canUndo { undos.append(item("Deshacer organización", #selector(organizeUndoFromMenu), enabled: free)) }
        if Paint.canUndo { undos.append(item("Quitar colores", #selector(unpaintFromMenu), enabled: free)) }
        if !lastTrashed.isEmpty { undos.append(item("Sacar de la papelera (\(lastTrashed.count))", #selector(restoreTrash))) }
        if !undos.isEmpty { files += [.separator()] + undos }
        menu.addItem(submenu("Archivos 🗂️", files))

        // Tarjeta SD: mandar, tamaño y traer de vuelta
        var sizes = Offload.presets.map { v in
            item("Más de " + Offload.human(v), #selector(setThreshold(_:)), obj: NSNumber(value: v), on: v == Offload.threshold)
        }
        sizes += [.separator(), item(Offload.presets.contains(Offload.threshold) ? "Otro tamaño…" : "Otro tamaño… (\(Offload.human(Offload.threshold)))",
                                     #selector(customThreshold), on: !Offload.presets.contains(Offload.threshold))]
        var sd = [item("Mandar pesados (más de \(Offload.human(Offload.threshold)))", #selector(offloadFromMenu), enabled: free),
                  submenu("Tamaño mínimo", sizes)]
        if Offload.canUndo { sd.append(item("Traer de vuelta", #selector(offloadUndoFromMenu), enabled: free)) }
        menu.addItem(submenu("Tarjeta SD 💾", sd))

        // Texto: lo copiado (corregir, tono) y resumir el link copiado
        menu.addItem(submenu("Texto copiado ✍️", [
            item("Corregir", #selector(writeFromMenu(_:)), obj: "fix"),
            item("Más formal", #selector(writeFromMenu(_:)), obj: "formal"),
            item("Más cercano", #selector(writeFromMenu(_:)), obj: "casual"),
            item("Más corto", #selector(writeFromMenu(_:)), obj: "shorter"),
            .separator(),
            item("Resumir la web copiada 📰", #selector(webFromMenu)),
            item("Redactar algo nuevo…", #selector(writeFromMenu(_:)), obj: "draft")]))

        // Correo y resúmenes
        var mail = [item("Resumen del día ☀️", #selector(summaryFromMenu(_:)), tag: 1),
                    item("Resumen de la semana", #selector(summaryFromMenu(_:)), tag: 7),
                    .separator(),
                    item("Organizar correos ✉️", #selector(mailFromMenu), enabled: free)]
        if MailOrganize.canUndo { mail.append(item("Deshacer orden de correos", #selector(mailUndoFromMenu), enabled: free)) }
        menu.addItem(submenu("Mi día ☀️", mail))

        menu.addItem(musicMenu())

        menu.addItem(.separator())
        menu.addItem(item(sleepMode ? "Despertar ☀️" : "Dormir 😴", #selector(toggleSleep), enabled: free))
        menu.addItem(submenu("Ajustes ⚙️", [
            item("Usar IA (Claude)", #selector(toggleAI), on: aiEnabled),
            item("Abrir al iniciar sesión", #selector(toggleLoginItem), enabled: Bundle.main.bundleURL.pathExtension == "app",
                 on: SMAppService.mainApp.status == .enabled)]))
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        return menu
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
