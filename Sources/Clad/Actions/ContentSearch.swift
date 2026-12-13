import Cocoa

// MARK: - Buscar por contenido: "el PDF donde hablaba del arriendo"
// Con IA, Haiku saca las palabras clave de la pregunta (solo ve tu pregunta, nunca tus archivos).
// Sin IA, se sacan quitando palabras de relleno. Después Spotlight busca dentro de los archivos y en sus nombres.
// "busca informe" (por nombre) sigue igual: esto solo responde a frases que hablan del contenido.

enum ContentSearch {
    struct Query: Equatable { var words: [String]; var kind: String? }

    /// Frases que piden buscar por lo que dice el archivo, no por su nombre
    static let triggers = ["donde hablaba", "donde habla", "donde decia", "donde dice", "donde sale", "donde salia", "donde aparece",
                           "donde mencion", "que habla", "que hablaba", "que dice", "que decia", "que menciona", "que mencionaba",
                           "que contiene", "que tenia el texto", "que tiene el texto", "con el texto", "por contenido",
                           "busca dentro", "buscar dentro", "dentro de los archivos", "en el contenido", "que trata de", "que trataba de",
                           "sobre el tema", "que hable de", "que hablen de"]

    static func isRequest(_ q: String) -> Bool {
        let f = FileSearch.fold(q)
        return triggers.contains { f.contains($0) }
    }

    /// Tipos de archivo que se pueden pedir con palabras comunes → tipo de Spotlight
    static let kinds: [(words: [String], uti: String, label: String)] = [
        (["pdf", "pdfs"], "com.adobe.pdf", "PDF"),
        (["word", "docx", "doc"], "org.openxmlformats.wordprocessingml.document", "Word"),
        (["excel", "planilla", "planillas", "xlsx", "hoja de calculo"], "org.openxmlformats.spreadsheetml.sheet", "Excel"),
        (["presentacion", "presentaciones", "powerpoint", "pptx", "keynote", "diapositiva", "diapositivas"], "public.presentation", "presentación"),
        (["nota de texto", "txt", "texto plano"], "public.plain-text", "texto"),
        (["correo", "email", "mail"], "com.apple.mail.emlx", "correo"),
        (["foto", "fotos", "imagen", "imagenes"], "public.image", "imagen")]

    static let fillers: Set<String> = ["hablaba", "habla", "hablan", "hable", "hablen", "decia", "dice", "menciona", "mencionaba",
        "contiene", "tenia", "tiene", "texto", "contenido", "dentro", "trata", "trataba", "sobre", "tema", "sale", "salia",
        "aparece", "aparecia", "algo", "cosa", "cosas", "pdf", "pdfs", "word", "excel", "planilla", "presentacion", "documento",
        "documentos", "doc", "docx", "xlsx", "pptx", "para", "como", "cual", "cuando", "unos", "unas", "eso", "esto", "este", "esta"]

    /// Sin IA: palabras que quedan al quitar el relleno de la pregunta
    static func localQuery(_ q: String) -> Query {
        let f = FileSearch.fold(q)
        let kind = kinds.first { k in k.words.contains { f.range(of: "\\b\($0)\\b", options: .regularExpression) != nil } }?.uti
        let words = FileSearch.terms(from: q).filter { !fillers.contains($0) && $0.count >= 3 }
        return Query(words: Array(words.prefix(4)), kind: kind)
    }

    // MARK: Con IA

    static let aiSystem = "Conviertes preguntas en búsquedas de archivos. Respondes SOLO con JSON, sin texto alrededor."

    static func aiPrompt(_ q: String) -> String {
        """
        El usuario busca un archivo en su Mac y describe lo que tiene adentro. Saca de 1 a 3 palabras clave que \
        probablemente aparezcan escritas DENTRO del archivo (sustantivos concretos, nombres propios; sin tildes problemáticas \
        está bien igual), en el idioma de la pregunta, de la más importante a la menos. Si menciona un tipo de archivo, ponlo.
        Tipos posibles: pdf, word, excel, presentacion, texto, correo, imagen, o null.
        Formato: {"palabras":["arriendo","contrato"],"tipo":"pdf"}

        Pregunta: \(q)
        """
    }

    static func parseAI(_ text: String) -> Query? {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"),
              let data = String(text[a...b]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = obj["palabras"] as? [String] else { return nil }
        // solo letras, números y espacios: no se puede colar nada en la consulta de Spotlight
        let words = raw.map { $0.filter { $0.isLetter || $0.isNumber || $0 == " " }.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= 2 }
        guard !words.isEmpty else { return nil }
        let tipo = (obj["tipo"] as? String).map { FileSearch.fold($0) }
        let kind = tipo.flatMap { t in kinds.first { $0.words.contains(t) || FileSearch.fold($0.label) == t }?.uti }
        return Query(words: Array(words.prefix(3)), kind: kind)
    }

    // MARK: Spotlight

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "*", with: "")
    }

    /// Consulta de Spotlight: cada palabra dentro del texto o en el nombre; todas (AND) o alguna (OR)
    static func spotlightQuery(_ q: Query, all: Bool) -> String {
        let parts = q.words.map { w -> String in
            let e = escape(w)
            return "(kMDItemTextContent == \"\(e)*\"cdw || kMDItemFSName == \"*\(e)*\"cd || kMDItemTitle == \"*\(e)*\"cd)"
        }
        var s = parts.joined(separator: all ? " && " : " || ")
        if parts.count > 1 { s = "(\(s))" }
        if let k = q.kind { s += " && kMDItemContentTypeTree == \"\(k)\"" }
        return s
    }

    static var searchRoot = FileManager.default.homeDirectoryForCurrentUser     // para pruebas

    /// Corre mdfind (con tope de 15 s) y devuelve archivos ordenados del más reciente al más antiguo
    static func run(_ query: String) -> [URL] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        p.arguments = ["-onlyin", searchRoot.path, query]
        let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
        guard (try? p.run()) != nil else { return [] }
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: killer)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit(); killer.cancel()
        let lines = String(data: data, encoding: .utf8)?.split(separator: "\n").map(String.init) ?? []
        let urls = lines.filter { path in
            !path.contains("/Library/") && !path.contains("/.") && !path.contains(".app/") && !path.contains("/node_modules/")
        }.map { URL(fileURLWithPath: $0) }
        .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true }
        func mod(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        return urls.sorted { mod($0) > mod($1) }
    }

    /// Busca primero con todas las palabras; si no aparece nada, con cualquiera de ellas
    static func search(_ q: Query) -> (hits: [FileSearch.Hit], loose: Bool, anyKind: Bool) {
        guard !q.words.isEmpty else { return ([], false, false) }
        var urls = run(spotlightQuery(q, all: true)), loose = false
        let anyKind = false
        if urls.isEmpty && q.words.count > 1 { urls = run(spotlightQuery(q, all: false)); loose = true }
        // pediste un tipo ("el Excel…") y no hay: busca en cualquier tipo de archivo
        if urls.isEmpty && q.kind != nil {
            var any = q; any.kind = nil
            let r = search(any)
            return (r.hits, r.loose, !r.hits.isEmpty)
        }
        let hits = urls.prefix(15).map { u -> FileSearch.Hit in
            let name = FileSearch.fold(u.lastPathComponent)
            let inName = q.words.filter { name.contains(FileSearch.fold($0)) }
            let mod = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            var note = inName.isEmpty ? "lo menciona adentro" : "\"\(inName.joined(separator: "\", \""))\" en el nombre"
            if let m = mod { note += " · modificado " + Unused.ago(m) }
            return FileSearch.Hit(url: u, note: note)
        }
        return (Array(hits), loose, anyKind)
    }
}
