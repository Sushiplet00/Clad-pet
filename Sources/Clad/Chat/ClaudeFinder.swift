import Cocoa

// MARK: - Dónde está el comando `claude`
//
// Antes se buscaba solo en tres carpetas (~/.local/bin, /opt/homebrew/bin, /usr/local/bin). Quien instaló Claude Code
// con npm usando nvm, volta, fnm o un prefijo propio, o con el instalador antiguo (~/.claude/local), recibía
// "no encontré claude" aunque lo tuviera. Ahora: primero las carpetas conocidas (es solo mirar si existe el archivo),
// y si no está en ninguna, se le pregunta una vez a la shell del usuario (`command -v claude`), con tope de 5 s
// y en segundo plano; esa ruta vive solo en memoria. Si tampoco aparece, se puede elegir a mano en Ajustes → IA
// y esa sí se recuerda (clave `claudeRuta`).

enum ClaudeFinder {
    private static let lock = NSLock()
    private static var fromShell: String?
    private static var asked = false

    /// La que eligió el usuario a mano en Ajustes → IA (solo si no apareció sola). Va primero.
    static var manual: String? {
        get { UserDefaults.standard.string(forKey: "claudeRuta") }
        set { UserDefaults.standard.set(newValue, forKey: "claudeRuta") }
    }

    /// La ruta de `claude`, o nil si no está instalado (o todavía no se terminó de preguntar a la shell)
    static var path: String? {
        let fm = FileManager.default
        if let m = manual, fm.isExecutableFile(atPath: m) { return m }
        if let p = known().first(where: { fm.isExecutableFile(atPath: $0) }) { return p }
        lock.lock(); defer { lock.unlock() }
        if let p = fromShell, fm.isExecutableFile(atPath: p) { return p }
        return nil
    }

    /// Las carpetas donde suelen quedar los instaladores. Las de versiones (nvm, fnm) se recorren, la más nueva primero.
    static func known() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var list = ["\(home)/.local/bin/claude",              // instalador oficial
                    "\(home)/.claude/local/claude",           // instalador antiguo
                    "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
                    "\(home)/.npm-global/bin/claude", "\(home)/.volta/bin/claude", "\(home)/.bun/bin/claude",
                    "\(home)/.asdf/shims/claude", "\(home)/.local/share/mise/shims/claude", "\(home)/Library/pnpm/claude"]
        for (dir, sub) in [("\(home)/.nvm/versions/node", "bin"),
                           ("\(home)/.local/share/fnm/node-versions", "installation/bin"),
                           ("\(home)/Library/Application Support/fnm/node-versions", "installation/bin")] {
            let versions = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            list += versions.map { "\(dir)/\($0)/\(sub)/claude" }
        }
        return list
    }

    /// Al abrir Clad: si no está en las carpetas conocidas, le pregunta a la shell del usuario dónde está
    static func lookUpInBackground() {
        lock.lock()
        let already = asked; asked = true
        lock.unlock()
        guard !already, path == nil else { return }
        DispatchQueue.global(qos: .utility).async {
            let shell = ProcessInfo.processInfo.environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
            let p = Process()
            p.executableURL = URL(fileURLWithPath: shell)
            // -i: nvm y compañía suelen cargarse en .zshrc, que solo se lee en una shell interactiva
            p.arguments = ["-l", "-i", "-c", "echo \"CLADPATH=$(command -v claude)\""]
            let out = Pipe()
            p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: killer)
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit(); killer.cancel()
            // Solo la línea marcada: el .zshrc puede imprimir otras cosas antes
            let line = String(decoding: data, as: UTF8.self).split(separator: "\n").last { $0.hasPrefix("CLADPATH=") }
            let found = line.map { String($0.dropFirst("CLADPATH=".count)).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            guard found.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: found) else { return }
            lock.lock(); fromShell = found; lock.unlock()
        }
    }
}


extension ClaudeFinder {
    /// Ajustes → IA → "Elegir dónde está claude…": un panel para buscar el archivo (muestra las carpetas ocultas,
    /// porque casi siempre está en una). true si se eligió uno que se puede ejecutar.
    static func choose() -> Bool {
        let panel = NSOpenPanel()
        panel.title = "¿Dónde está claude?"
        panel.message = "Busca el archivo «claude». En la Terminal, «command -v claude» te dice dónde está."
        panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.treatsFilePackagesAsDirectories = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let u = panel.url, FileManager.default.isExecutableFile(atPath: u.path) else { return false }
        manual = u.path
        return true
    }
}
