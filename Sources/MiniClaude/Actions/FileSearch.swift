import Cocoa

// MARK: - Buscar dónde quedó un archivo

enum FileSearch {
    struct Hit { let url: URL; let note: String? }

    static let home = FileManager.default.homeDirectoryForCurrentUser
    static func fold(_ s: String) -> String { s.lowercased().folding(options: .diacriticInsensitive, locale: nil) }

    /// Palabras de la pregunta que no son parte del nombre del archivo
    static let stop: Set<String> = [
        "busca", "buscar", "buscame", "encuentra", "encuentrame", "donde", "esta", "estan", "quedo", "quedaron",
        "guarde", "guardaste", "guardo", "deje", "dejaste", "movi", "moviste", "movio", "puse", "pusiste",
        "el", "la", "los", "las", "lo", "un", "una", "mi", "mis", "tu", "archivo", "archivos", "que", "estaba",
        "estaban", "en", "del", "de", "al", "escritorio", "desktop", "por", "favor", "me", "puedes", "se", "y", "con"]

    /// ¿El mensaje del chat pide buscar un archivo?
    static func isRequest(_ s: String) -> Bool {
        let f = fold(s).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "¿?¡!")))
        if ["busca", "buscar", "buscame", "encuentra", "encuentrame"].contains(where: { f.hasPrefix($0) }) { return true }
        let fileWords = ["archivo", "carpeta", "escritorio", "documento", "foto", "imagen", "captura", "pdf",
                         "guarde", "movi", "deje", "moviste", "guardaste", "puse"]
        return f.contains("donde") && fileWords.contains(where: { f.contains($0) })
    }

    /// Lo que hay que buscar: el texto entre comillas, o las palabras que no son de relleno
    static func terms(from q: String) -> [String] {
        if let r = q.range(of: "\"[^\"]+\"|“[^”]+”|'[^']+'", options: .regularExpression) {
            return [fold(String(q[r]).trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'")))]
        }
        let keep = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        let words = fold(q).components(separatedBy: keep.inverted)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { !$0.isEmpty && !stop.contains($0) }
        // "la foto del asado": "foto" describe el archivo pero no suele estar en su nombre
        let generic: Set<String> = ["foto", "fotos", "imagen", "imagenes", "documento", "documentos", "video",
                                    "videos", "captura", "capturas", "pdf", "cancion", "audio", "carpeta"]
        let specific = words.filter { !generic.contains($0) }
        return specific.isEmpty ? words : specific
    }

    static func search(_ q: String) -> (terms: [String], hits: [Hit]) {
        let t = terms(from: q)
        guard !t.isEmpty else { return (t, []) }
        func matches(_ name: String) -> Bool { let n = fold(name); return t.allSatisfy { n.contains($0) } }
        var hits: [Hit] = [], seen = Set<String>()
        func add(_ u: URL, _ note: String?) {
            let p = u.standardizedFileURL.path
            guard !seen.contains(p), FileManager.default.fileExists(atPath: p) else { return }
            seen.insert(p); hits.append(Hit(url: URL(fileURLWithPath: p), note: note))
        }
        // 1. Lo que Mini Claude movió al ordenar u organizar (y no se ha deshecho)
        for e in History.entries.reversed() where !e.undone && e.kind != .paint && e.kind != .sd && e.kind != .trash {
            for m in e.moves where matches(URL(fileURLWithPath: m.from).lastPathComponent) {
                add(URL(fileURLWithPath: m.to), "lo moví ahí: " + e.title.prefix(1).lowercased() + String(e.title.dropFirst()))
            }
        }
        // 2. El escritorio y las carpetas que dijiste que usas seguido ("Sobre ti"), a fondo
        for root in [Tidy.desktop] + Profile.searchFolders {
            guard hits.count < 15, let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil,
                                                   options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var visited = 0
            for case let u as URL in en {
                visited += 1
                if visited > 5000 || hits.count >= 15 { break }
                if en.level > 4 { en.skipDescendants(); continue }
                if matches(u.lastPathComponent) { add(u, nil) }
            }
        }
        // 3. El resto de tus archivos, con Spotlight
        if hits.count < 8 {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
            p.arguments = ["-onlyin", home.path, "-name", t[0]]
            let out = Pipe()
            p.standardOutput = out; p.standardError = FileHandle.nullDevice
            if (try? p.run()) != nil {
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                for line in String(decoding: data, as: UTF8.self).split(separator: "\n").prefix(300) {
                    let u = URL(fileURLWithPath: String(line))
                    if matches(u.lastPathComponent) && !u.path.contains("/Library/") { add(u, nil) }
                    if hits.count >= 12 { break }
                }
            }
        }
        return (t, Array(hits.prefix(10)))
    }

    /// "Escritorio/Imágenes" o "~/Downloads/..." en vez de la ruta completa
    static func pretty(_ dir: URL) -> String {
        let p = dir.path, d = Tidy.desktop.path
        if p == d { return "Escritorio" }
        if p.hasPrefix(d + "/") { return "Escritorio/" + p.dropFirst(d.count + 1) }
        if p.hasPrefix(home.path) { return "~" + p.dropFirst(home.path.count) }
        return p
    }
}
