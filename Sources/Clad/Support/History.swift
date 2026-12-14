import Cocoa

// MARK: - Lo último que hice: un solo registro de lo que Clad movió, pintó o mandó a la papelera
// Antes cada acción tenía su archivo (ultimo-orden.json, organizar.json, ultimo-color.json, ultimo-sd.json) y la papelera
// solo se recordaba en memoria. Ahora todo va a historial.json y cada fila se puede deshacer por separado,
// desde la ventana "Lo último que hice" (Archivos → Lo último que hice) o con las frases de siempre en el chat.
// Guarda solo lo que Clad hizo (de dónde a dónde movió cada archivo), nunca lo que hay dentro de los archivos.
// Correos y calendario siguen con su propio deshacer en Mi día.

struct HistoryEntry: Codable {
    enum Kind: String, Codable { case tidy, organize, rules, paint, sd, trash }
    var id = UUID().uuidString
    var date = Date()
    let kind: Kind
    var title: String                   // "Ordené 12 archivos de Escritorio por tipo"
    var moves: [Move] = []              // de dónde a dónde (también la papelera y la SD)
    var createdDirs: [String] = []      // carpetas que creó Clad: al deshacer se borran si quedaron vacías
    var tags: [Paint.Change] = []       // colorear: las etiquetas que tenía cada carpeta antes
    var undoneAt: Date? = nil
    var note: String? = nil             // "faltan 2: su lugar original está ocupado"

    var undone: Bool { undoneAt != nil }
    var count: Int { kind == .paint ? tags.count : moves.count }
}

enum History {
    static let maxEntries = 40
    static let changed = Notification.Name("CladHistoryChanged")
    static var url: URL { supportDir.appendingPathComponent("historial.json") }

    private static var cache: [HistoryEntry]?
    private static let lock = NSRecursiveLock()        // buscar archivos lo lee desde otro hilo

    /// De la más vieja a la más nueva
    static var entries: [HistoryEntry] {
        lock.lock(); defer { lock.unlock() }
        if let c = cache { return c }
        let e = load()
        cache = e
        return e
    }

    static func load() -> [HistoryEntry] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return migrate() }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        // Una fila sin nada adentro es de una tarea que se cortó antes del primer archivo: no hay qué deshacer
        if let d = try? Data(contentsOf: url), let e = try? dec.decode([HistoryEntry].self, from: d) { return e.filter { $0.count > 0 || $0.undone } }
        // Dañado: no lo piso, lo aparto para poder revisarlo
        try? fm.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension("danado-\(Int(Date().timeIntervalSince1970)).json"))
        return []
    }

    @discardableResult
    static func save(_ e: [HistoryEntry]) -> Bool {
        var all = e
        // Tope: primero se van las filas ya deshechas, después las más viejas. Nunca una de la SD sin traer de vuelta
        // (es la única forma de saber qué archivos de la tarjeta son tuyos y de dónde venían).
        while all.count > maxEntries {
            if let i = all.firstIndex(where: { $0.undone }) { all.remove(at: i) }
            else if let i = all.firstIndex(where: { $0.kind != .sd }) { all.remove(at: i) }
            else { break }
        }
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        lock.lock()
        guard let d = try? enc.encode(all), (try? d.write(to: url, options: .atomic)) != nil else { lock.unlock(); return false }
        cache = all
        lock.unlock()
        DispatchQueue.main.async { NotificationCenter.default.post(name: changed, object: nil) }
        return true
    }

    static func add(_ e: HistoryEntry) { var all = entries; all.append(e); save(all) }

    static func update(_ id: String, _ change: (inout HistoryEntry) -> Void) {
        var all = entries
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        change(&all[i])
        save(all)
    }

    static func entry(_ id: String) -> HistoryEntry? { entries.first { $0.id == id } }
    static func remove(_ id: String) { save(entries.filter { $0.id != id }) }

    /// La más nueva sin deshacer de esos tipos
    static func latest(_ kinds: Set<HistoryEntry.Kind>) -> HistoryEntry? { entries.last { kinds.contains($0.kind) && !$0.undone } }
    static func canUndo(_ kinds: Set<HistoryEntry.Kind>) -> Bool { latest(kinds) != nil }
    static var pendingCount: Int { entries.filter { !$0.undone }.count }

    // MARK: Deshacer (lo rápido; traer de la SD va en Pet.undoHistory, en segundo plano)

    struct UndoResult { var ok = 0; var occupied = 0; var gone = 0; var left: [Move] = [] }

    /// Devuelve cada archivo a su lugar, del último movimiento al primero. Solo si sigue donde lo dejé,
    /// su lugar original está libre y la carpeta original existe (no inventa carpetas en un disco desconectado).
    static func revertMoves(_ moves: [Move], createdDirs: [String]) -> UndoResult {
        let fm = FileManager.default
        var r = UndoResult()
        for m in moves.reversed() {
            guard fm.fileExists(atPath: m.to) else { r.gone += 1; continue }
            var isDir: ObjCBool = false
            let parent = URL(fileURLWithPath: m.from).deletingLastPathComponent().path
            guard !fm.fileExists(atPath: m.from), fm.fileExists(atPath: parent, isDirectory: &isDir), isDir.boolValue else {
                r.occupied += 1; r.left.insert(m, at: 0); continue
            }
            if (try? fm.moveItem(atPath: m.to, toPath: m.from)) != nil { r.ok += 1 } else { r.occupied += 1; r.left.insert(m, at: 0) }
        }
        removeIfEmpty(createdDirs)
        return r
    }

    /// Borra las carpetas que creó Clad solo si quedaron vacías (un .DS_Store no cuenta). Las más hondas primero.
    static func removeIfEmpty(_ dirs: [String]) {
        let fm = FileManager.default
        for dir in dirs.sorted(by: { $0.count > $1.count }) {
            let rest = (try? fm.contentsOfDirectory(atPath: dir))?.filter { $0 != ".DS_Store" } ?? ["?"]
            if rest.isEmpty { try? fm.removeItem(atPath: dir) }
        }
    }

    /// Texto para el chat y la ventana después de deshacer archivos
    static func message(_ r: UndoResult, verb: String = "Devolví") -> String {
        var msg = r.ok > 0 ? "\(verb) \(r.ok) archivo(s) a su lugar." : "No pude devolver nada."
        if r.gone > 0 { msg += " \(r.gone) ya no estaban donde los dejé (los moviste, renombraste o borraste), así que no los toco." }
        if r.occupied > 0 { msg += " \(r.occupied) no volvieron porque su lugar original está ocupado o la carpeta ya no existe; quedan pendientes en Lo último que hice." }
        return msg
    }

    /// Después de deshacer: si no queda nada pendiente la fila queda como deshecha; si quedan, se guarda lo que falta
    static func finish(_ id: String, _ r: UndoResult) {
        update(id) { e in
            if r.left.isEmpty { e.undoneAt = Date(); e.note = r.gone > 0 ? "\(r.gone) ya no estaban donde los dejé" : nil }
            else { e.moves = r.left; e.note = "Faltan \(r.left.count): su lugar original está ocupado" }
        }
    }

    // MARK: Traer los registros viejos, una sola vez

    /// La primera vez que no existe historial.json: lee los registros de antes y los aparta como .migrado
    /// (no los borra). Si algo no se puede leer, se deja tal cual.
    static func migrate() -> [HistoryEntry] {
        let fm = FileManager.default
        var out: [HistoryEntry] = [], used: [URL] = []
        func date(_ u: URL) -> Date { (try? fm.attributesOfItem(atPath: u.path)[.modificationDate] as? Date) ?? Date() }
        func file(_ n: String) -> URL { supportDir.appendingPathComponent(n) }

        let tidy = file("ultimo-orden.json")
        if let d = try? Data(contentsOf: tidy), let m = try? JSONDecoder().decode([Move].self, from: d) {
            if !m.isEmpty {
                out.append(HistoryEntry(date: date(tidy), kind: .tidy, title: "Ordené \(m.count) archivo(s) por tipo",
                                        moves: m, createdDirs: Tidy.guessCreated(m)))
            }
            used.append(tidy)
        }
        struct OldBatch: Codable { let moves: [Move]; let createdDirs: [String] }
        let org = file("organizar.json")
        if let d = try? Data(contentsOf: org), let s = try? JSONDecoder().decode([OldBatch].self, from: d) {
            for b in s where !b.moves.isEmpty {
                out.append(HistoryEntry(date: date(org), kind: .organize, title: "Organicé \(b.moves.count) archivo(s)",
                                        moves: b.moves, createdDirs: b.createdDirs))
            }
            used.append(org)
        }
        let paint = file("ultimo-color.json")
        if let d = try? Data(contentsOf: paint), let c = try? JSONDecoder().decode([Paint.Change].self, from: d) {
            if !c.isEmpty { out.append(HistoryEntry(date: date(paint), kind: .paint, title: "Pinté \(c.count) carpeta(s)", tags: c)) }
            used.append(paint)
        }
        let sd = file("ultimo-sd.json")
        if let d = try? Data(contentsOf: sd), let m = try? JSONDecoder().decode([Move].self, from: d) {
            if !m.isEmpty { out.append(HistoryEntry(date: date(sd), kind: .sd, title: "Mandé \(m.count) archivo(s) a la tarjeta", moves: m)) }
            used.append(sd)
        }
        out.sort { $0.date < $1.date }
        guard save(out) else { return out }
        for u in used {
            let to = u.appendingPathExtension("migrado")
            try? fm.removeItem(at: to)
            try? fm.moveItem(at: u, to: to)
        }
        return out
    }

    // MARK: Pedidos por chat

    /// "qué hiciste", "lo último que hiciste", "historial", "deshacer" a secas
    static func isRequest(_ q: String) -> Bool {
        let f = FileSearch.fold(q).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        return f.contains("historial") || f.contains("que hiciste") || f.contains("que has hecho") || f.contains("ultimo que hiciste")
            || ["deshacer", "deshaz", "deshaz algo", "quiero deshacer algo"].contains(f)
    }
}
