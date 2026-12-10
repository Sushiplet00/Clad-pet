import Cocoa

// MARK: - Pintar las carpetas del escritorio con etiquetas de color del Finder (con deshacer)

enum Paint {
    static let key = "com.apple.metadata:_kMDItemUserTags"
    static var logURL: URL { Tidy.logURL.deletingLastPathComponent().appendingPathComponent("ultimo-color.json") }
    /// Tipo de contenido → (nombre de la etiqueta, número de color del Finder, color para la animación)
    static let palette: [String: (name: String, index: Int, color: NSColor)] = [
        "Imágenes":    ("Verde", 2, NSColor(srgbRed: 0.35, green: 0.75, blue: 0.35, alpha: 1)),
        "Capturas":    ("Amarillo", 5, NSColor(srgbRed: 0.95, green: 0.80, blue: 0.20, alpha: 1)),
        "Documentos":  ("Azul", 4, NSColor(srgbRed: 0.30, green: 0.55, blue: 0.95, alpha: 1)),
        "Videos":      ("Morado", 3, NSColor(srgbRed: 0.65, green: 0.40, blue: 0.85, alpha: 1)),
        "Audio":       ("Naranja", 7, NSColor(srgbRed: 0.95, green: 0.55, blue: 0.20, alpha: 1)),
        "Comprimidos": ("Gris", 1, NSColor(white: 0.60, alpha: 1))]
    static let colorNames: Set<String> = ["Gris", "Verde", "Morado", "Azul", "Amarillo", "Rojo", "Naranja",
                                          "Gray", "Green", "Purple", "Blue", "Yellow", "Red", "Orange"]

    struct Change: Codable { let path: String; let old: Data? }
    struct Job { let url: URL; let kind: String }

    static func readRaw(_ p: String) -> Data? {
        let n = getxattr(p, key, nil, 0, 0, 0)
        guard n > 0 else { return nil }
        var d = Data(count: n)
        let r = d.withUnsafeMutableBytes { getxattr(p, key, $0.baseAddress, n, 0, 0) }
        return r > 0 ? d : nil
    }

    static func writeRaw(_ p: String, _ d: Data?) {
        if let d = d { _ = d.withUnsafeBytes { setxattr(p, key, $0.baseAddress, d.count, 0, 0) } }
        else { removexattr(p, key, 0) }
    }

    /// Qué tiene mayormente la carpeta (al menos la mitad de sus archivos de un mismo tipo)
    static func kind(of folder: URL) -> String? {
        if palette[folder.lastPathComponent] != nil { return folder.lastPathComponent }   // Imágenes, Documentos…
        guard let en = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                      options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        var counts: [String: Int] = [:], total = 0
        for case let u as URL in en {
            if en.level > 2 { en.skipDescendants(); continue }
            if (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { continue }
            total += 1
            counts[Tidy.category(u), default: 0] += 1
            if total >= 2000 { break }
        }
        guard total > 0, let best = counts.filter({ palette[$0.key] != nil }).max(by: { $0.value < $1.value }),
              Double(best.value) >= 0.5 * Double(total) else { return nil }
        return best.key
    }

    /// Las carpetas del escritorio (no las apps) y el color que les toca
    static func plan() throws -> (jobs: [Job], skipped: Int) {
        let items = try FileManager.default.contentsOfDirectory(at: Tidy.desktop,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])
        var jobs: [Job] = [], skipped = 0
        for u in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            guard v?.isDirectory == true, v?.isPackage != true else { continue }
            if let k = kind(of: u) { jobs.append(Job(url: u, kind: k)) } else { skipped += 1 }
        }
        return (jobs, skipped)
    }

    /// Le pone la etiqueta de color, conservando las demás etiquetas que ya tenía
    static func apply(_ job: Job) -> Change? {
        guard let c = palette[job.kind] else { return nil }
        let p = job.url.path
        let old = readRaw(p)
        var tags = old.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String] } ?? []
        tags = tags.filter { !colorNames.contains($0.components(separatedBy: "\n")[0]) }
        tags.append("\(c.name)\n\(c.index)")
        guard let data = try? PropertyListSerialization.data(fromPropertyList: tags, format: .binary, options: 0) else { return nil }
        writeRaw(p, data)
        return Change(path: p, old: old)
    }

    static func saveLog(_ changes: [Change]) {
        if let data = try? JSONEncoder().encode(changes) { try? data.write(to: logURL) }
    }

    static var canUndo: Bool { FileManager.default.fileExists(atPath: logURL.path) }

    /// Deja cada carpeta con las etiquetas que tenía antes
    static func undo() -> Int {
        guard let data = try? Data(contentsOf: logURL),
              let changes = try? JSONDecoder().decode([Change].self, from: data) else { return 0 }
        var n = 0
        for c in changes where FileManager.default.fileExists(atPath: c.path) { writeRaw(c.path, c.old); n += 1 }
        try? FileManager.default.removeItem(at: logURL)
        return n
    }
}
