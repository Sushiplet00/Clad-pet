import Cocoa

// MARK: - Carpetas vigiladas: Clad solo mueve archivos que estén en estas carpetas (o dentro de ellas)
// Por defecto Escritorio y Descargas. Las eliges tú en Archivos → Organizar → Reglas y carpetas.
// Aplica a ordenar por tipo, organizar, aplicar reglas y sugerir papelera. La SD busca más amplio a propósito
// (Escritorio, Descargas, Documentos, Películas y las vigiladas) porque siempre muestra el plan y pide un sí.
// No aplica a lo que tú le sueltas encima para tirarlo a la papelera (eso lo eliges archivo por archivo),
// ni a colorear carpetas (no mueve nada) ni a limpiar la caché (no son tus archivos).

enum Watched {
    static let key = "carpetasVigiladas"
    static let maxFolders = 5
    static let home = FileManager.default.homeDirectoryForCurrentUser

    static var defaults: [URL] { [home.appendingPathComponent("Desktop"), home.appendingPathComponent("Downloads")] }

    /// Lo que elegiste, tal cual (incluso si una carpeta no existe ahora, por ejemplo un disco desconectado)
    static var saved: [URL] {
        get {
            guard let paths = UserDefaults.standard.array(forKey: key) as? [String] else { return defaults }
            return paths.map { URL(fileURLWithPath: $0) }
        }
        set { UserDefaults.standard.set(Array(newValue.prefix(maxFolders)).map { $0.standardizedFileURL.path }, forKey: key) }
    }

    /// Las vigiladas que existen ahora
    static var folders: [URL] {
        saved.filter { u in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir) && isDir.boolValue
        }
    }

    /// "Escritorio", "Descargas"… como las muestra el Finder en tu idioma
    static func name(_ u: URL) -> String { FileManager.default.displayName(atPath: u.path) }

    /// Ruta comparable: sin "..", sin enlaces simbólicos
    static func norm(_ u: URL) -> String { u.standardizedFileURL.resolvingSymlinksInPath().path }

    static func inside(_ p: String, _ root: String) -> Bool { p == root || p.hasPrefix(root.hasSuffix("/") ? root : root + "/") }

    /// ¿Esta carpeta es vigilada o está dentro de una vigilada?
    static func contains(_ dir: URL) -> Bool {
        let p = norm(dir)
        return folders.contains { inside(p, norm($0)) }
    }

    /// Destinos que escribiste tú (reglas y "Sobre ti"): ahí sí puede dejar archivos aunque no estén vigilados
    static var userDestinations: [String] {
        Rules.current.rules.map { norm($0.dest) } + (Profile.current?.destinations.values.map { norm(URL(fileURLWithPath: $0)) } ?? [])
            + Learned.destinations.map { norm($0) }
    }

    /// La última revisión antes de mover: el archivo sale de una carpeta vigilada, y llega a una vigilada
    /// o a una carpeta que escribiste tú. Si no, no se mueve.
    static func allows(_ m: Move) -> Bool {
        let from = URL(fileURLWithPath: m.from).deletingLastPathComponent()
        guard contains(from) else { return false }
        let to = norm(URL(fileURLWithPath: m.to).deletingLastPathComponent())
        return contains(URL(fileURLWithPath: to)) || userDestinations.contains { inside(to, $0) }
    }

    /// ¿Sirve como carpeta vigilada? Nil = sí. Tu carpeta de usuario entera o carpetas del sistema, no.
    static func problem(with u: URL, current: [URL]) -> String? {
        let p = norm(u), h = norm(home)
        if p == "/" || p == h || p == "/Users" || p == "/Volumes" { return "Es demasiado amplia: elige una carpeta más específica, como Descargas." }
        for bad in [h + "/Library", "/System", "/Library", "/usr", "/bin", "/sbin", "/private", "/Applications", h + "/Applications"]
            where inside(p, bad) { return "Esa carpeta es del sistema o de apps; ahí no ordeno." }
        if (try? u.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true { return "Es la raíz de un disco: elige una carpeta dentro." }
        for c in current {
            let q = norm(c)
            if q == p { return "Ya está en la lista." }
            if inside(p, q) { return "Ya está dentro de \(name(c)), que está vigilada." }
            if inside(q, p) { return "Contiene a \(name(c)), que ya está vigilada. Quita esa primero si prefieres vigilar esta." }
        }
        return nil
    }

    struct NotWatched: LocalizedError {
        let folder: URL
        var errorDescription: String? {
            "\(Watched.name(folder)) no está en tus carpetas vigiladas, así que no muevo nada ahí. "
            + "Puedes agregarla en clic derecho → Archivos → Organizar → Reglas y carpetas."
        }
    }
}

// MARK: - Reglas en texto plano: "las facturas van a Documentos/Facturas"
// Viven en reglas.txt (Application Support/MiniClaude), lo único que escribes tú. Clad nunca agrega reglas solo.
// Se aplican antes que cualquier otra clasificación (por tipo, por proyecto con IA o por fecha), y las entiende
// Swift, sin IA: así el resultado es predecible y funciona igual con o sin IA. La primera regla que calza gana.

struct Rule {
    let line: Int
    let text: String
    let terms: [String]          // palabras del nombre ("factura" calza con "Factura_2024_03.pdf")
    let exts: Set<String>        // extensiones (".dmg", "pdf")
    let dest: URL
    let label: String            // como lo escribiste: "Documentos/Facturas"

    func matches(_ file: URL) -> Bool {
        let ext = file.pathExtension.lowercased()
        if !ext.isEmpty && exts.contains(ext) { return true }
        let name = FileSearch.fold(file.deletingPathExtension().lastPathComponent)
        let tokens = name.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        return terms.contains { t in tokens.contains { $0.hasPrefix(t) } }
    }

    /// Se puede usar ahora: la primera carpeta de la ruta existe (Documentos, un disco conectado…).
    /// Lo que viene después (Facturas) se crea al mover, y se borra al deshacer si quedó vacío.
    var usable: Bool {
        let fm = FileManager.default
        let home = Watched.home.standardizedFileURL.path
        let p = dest.standardizedFileURL.path
        if p.hasPrefix(home + "/") {
            let first = String(p.dropFirst(home.count + 1)).split(separator: "/").first.map(String.init) ?? ""
            return !first.isEmpty && fm.fileExists(atPath: home + "/" + first)
        }
        var isDir: ObjCBool = false
        return fm.fileExists(atPath: p, isDirectory: &isDir) && isDir.boolValue   // fuera de tu carpeta: tiene que existir entera
    }
}

enum Rules {
    static var url: URL { supportDir.appendingPathComponent("reglas.txt") }

    static let template = """
    # Tus reglas para ordenar. Una por línea; las que empiezan con # no cuentan.
    # Clad las aplica antes de inventar carpetas, y la primera que calza gana.
    # Ejemplos (bórrale el # a la que quieras usar):
    #   las facturas van a Documentos/Facturas
    #   boletas, recibos → Documentos/Boletas
    #   .dmg → Descargas/Instaladores
    #   los pdf van a Documentos/PDF
    # La carpeta se escribe desde tu carpeta de usuario (Documentos, Escritorio, Descargas, Imágenes,
    # Películas, Música…) o con ~/ al comienzo. La primera carpeta tiene que existir; lo de adentro lo creo yo.

    """

    struct Parsed { var rules: [Rule] = []; var problems: [String] = [] }

    /// Lo que dice reglas.txt ahora (o la plantilla si todavía no existe)
    static var text: String { (try? String(contentsOf: url, encoding: .utf8)) ?? template }

    private static var cached: Parsed?
    static var current: Parsed {
        if let c = cached { return c }
        let p = parse((try? String(contentsOf: url, encoding: .utf8)) ?? "")
        cached = p
        return p
    }

    @discardableResult
    static func save(_ s: String) -> Bool {
        guard (try? s.write(to: url, atomically: true, encoding: .utf8)) != nil else { return false }
        cached = nil
        return true
    }

    static let separators = ["→", "->", "=>", " van a ", " va a ", " van en ", " va en ", " a la carpeta ", ":"]
    static let filler: Set<String> = ["las", "los", "el", "la", "lo", "todo", "todos", "todas", "mis", "tus", "archivo", "archivos",
                                      "de", "del", "que", "digan", "dicen", "con", "nombre", "tipo", "en", "su", "sus"]
    static let knownExts: Set<String> = ["pdf", "dmg", "pkg", "zip", "rar", "7z", "jpg", "jpeg", "png", "heic", "gif", "webp", "mov", "mp4",
                                         "mp3", "wav", "m4a", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key",
                                         "csv", "txt", "rtf", "md", "svg", "psd", "ai", "fig", "sketch", "epub", "torrent", "iso", "ics"]
    static let homeNames: [String: String] = ["documentos": "Documents", "documents": "Documents", "escritorio": "Desktop",
                                              "desktop": "Desktop", "descargas": "Downloads", "downloads": "Downloads",
                                              "imagenes": "Pictures", "pictures": "Pictures", "fotos": "Pictures",
                                              "peliculas": "Movies", "movies": "Movies", "videos": "Movies",
                                              "musica": "Music", "music": "Music"]

    static func parse(_ text: String) -> Parsed {
        var out = Parsed()
        for (i, raw) in text.components(separatedBy: .newlines).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let n = i + 1
            let lower = line.lowercased()
            // el separador que aparece primero ("facturas: van a…" usa ":")
            guard let sep = separators.compactMap({ s in lower.range(of: s).map { (s, $0) } }).min(by: { $0.1.lowerBound < $1.1.lowerBound }) else {
                out.problems.append("Línea \(n): no veo a dónde va. Escríbela como «facturas → Documentos/Facturas»."); continue
            }
            let offset = lower.distance(from: lower.startIndex, to: sep.1.lowerBound)
            let left = String(line.prefix(offset))
            let right = String(line.dropFirst(offset + sep.0.count))

            var terms: [String] = [], exts = Set<String>()
            let pieces = FileSearch.fold(left).replacingOccurrences(of: " o ", with: ",").replacingOccurrences(of: " y ", with: ",")
                .split(separator: ",")
            for piece in pieces {
                let words = piece.split(separator: " ").map(String.init).filter { !filler.contains($0) }
                for w in words {
                    if w.hasPrefix("*.") { exts.insert(String(w.dropFirst(2))); continue }
                    if w.hasPrefix(".") && w.count > 1 { exts.insert(String(w.dropFirst())); continue }
                    if knownExts.contains(w) { exts.insert(w); continue }
                    if w.hasSuffix("s") && knownExts.contains(String(w.dropLast())) { exts.insert(String(w.dropLast())); continue }   // "pdfs"
                    var stem = w.filter { $0.isLetter || $0.isNumber }
                    if stem.count > 4 && stem.hasSuffix("s") { stem.removeLast() }     // facturas → factura
                    if stem.count >= 3 { terms.append(stem) }
                }
            }
            guard !terms.isEmpty || !exts.isEmpty else {
                out.problems.append("Línea \(n): no entiendo qué archivos son (usa palabras del nombre, de 3 letras o más, o una extensión como .pdf)."); continue
            }
            switch destination(right) {
            case .success(let (dest, label)):
                out.rules.append(Rule(line: n, text: line, terms: terms, exts: exts, dest: dest, label: label))
            case .failure(let e):
                out.problems.append("Línea \(n): \(e.msg)")
            }
        }
        return out
    }

    struct Bad: Error { let msg: String }

    /// "Documentos/Facturas" → ~/Documents/Facturas. Nunca dentro de Library, del sistema ni en carpetas ocultas.
    static func destination(_ raw: String) -> Result<(URL, String), Bad> {
        var s = raw.trimmingCharacters(in: .whitespaces)
        for q in ["\"", "'", "«", "»", "“", "”"] { s = s.replacingOccurrences(of: q, with: "") }
        while s.hasSuffix(".") || s.hasSuffix("/") { s.removeLast() }
        for prefix in ["la carpeta ", "carpeta ", "a "] where s.lowercased().hasPrefix(prefix) { s = String(s.dropFirst(prefix.count)) }
        s = s.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return .failure(Bad(msg: "falta la carpeta de destino.")) }
        let home = Watched.home
        var url: URL
        if s.hasPrefix("~/") { url = home.appendingPathComponent(String(s.dropFirst(2))) }
        else if s.hasPrefix("/") { url = URL(fileURLWithPath: s) }
        else {
            var parts = s.split(separator: "/").map(String.init)
            if let mapped = homeNames[FileSearch.fold(parts[0])] { parts[0] = mapped }
            url = parts.reduce(home) { $0.appendingPathComponent($1) }
        }
        url = url.standardizedFileURL
        let p = url.path, h = home.standardizedFileURL.path
        if url.pathComponents.contains(where: { $0.hasPrefix(".") }) { return .failure(Bad(msg: "no dejo archivos en carpetas ocultas.")) }
        for bad in [h + "/Library", "/System", "/Library", "/usr", "/bin", "/sbin", "/private", "/Applications"]
            where Watched.inside(p, bad) { return .failure(Bad(msg: "esa carpeta es del sistema; elige una tuya.")) }
        if p == h || p == "/" || p == "/Users" || p == "/Volumes" { return .failure(Bad(msg: "elige una carpeta más específica.")) }
        return .success((url, s))
    }

    /// La primera regla que calza y se puede usar ahora
    static func rule(for file: URL) -> Rule? {
        current.rules.first { $0.matches(file) && $0.usable }
    }

    /// Separa los archivos que siguen tus reglas (un grupo por destino) del resto.
    /// Los que ya están en la carpeta de su regla se quedan quietos.
    static func split(_ files: [URL]) -> (groups: [Organize.Group], rest: [URL]) {
        var byDest: [String: (label: String, dest: URL, files: [URL])] = [:], order: [String] = [], rest: [URL] = []
        for f in files {
            guard let r = rule(for: f) else { rest.append(f); continue }
            let key = Watched.norm(r.dest)
            if Watched.norm(f.deletingLastPathComponent()) == key { continue }
            if byDest[key] == nil { byDest[key] = (r.label, r.dest, []); order.append(key) }
            byDest[key]!.files.append(f)
        }
        let groups = order.map { k in Organize.Group(name: "→ " + byDest[k]!.label, files: byDest[k]!.files, dest: byDest[k]!.dest) }
        return (groups, rest)
    }
}
