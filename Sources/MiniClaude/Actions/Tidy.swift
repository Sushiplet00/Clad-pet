import Cocoa

// MARK: - Ordenar el escritorio en carpetas por tipo (con deshacer)

struct Move: Codable { let from: String; let to: String }

enum Tidy {
    static var desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    static var logURL = supportDir.appendingPathComponent("ultimo-orden.json")

    static func category(_ url: URL) -> String {
        let name = url.lastPathComponent.lowercased()
        if ["captura de pantalla", "grabación de pantalla", "screenshot", "screen shot", "screen recording"]
            .contains(where: { name.hasPrefix($0) }) { return "Capturas" }
        switch url.pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "tiff", "tif", "bmp", "svg", "raw": return "Imágenes"
        case "mov", "mp4", "m4v", "avi", "mkv", "webm": return "Videos"
        case "mp3", "wav", "m4a", "aac", "flac", "aiff": return "Audio"
        case "pdf", "doc", "docx", "txt", "rtf", "pages", "md", "odt",
             "xls", "xlsx", "csv", "numbers", "key", "ppt", "pptx": return "Documentos"
        case "zip", "rar", "7z", "tar", "gz", "dmg", "pkg": return "Comprimidos"
        default: return "Otros"
        }
    }

    /// Qué archivo va a qué carpeta. Las carpetas (y apps) que ya están en el escritorio no se tocan.
    static func plan(in root: URL? = nil) throws -> [Move] {
        let desktop = root ?? Tidy.desktop
        let fm = FileManager.default
        let items = try fm.contentsOfDirectory(at: desktop, includingPropertiesForKeys: [.isDirectoryKey],
                                               options: [.skipsHiddenFiles])
        var reserved = Set<String>()
        var moves: [Move] = []
        for url in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { continue }
            if root != nil && Profile.categories.contains(url.deletingLastPathComponent().lastPathComponent) { continue }
            let cat = category(url)
            let folder = (root == nil ? Profile.destination(for: cat) : nil) ?? desktop.appendingPathComponent(cat)
            var dest = folder.appendingPathComponent(url.lastPathComponent)
            var n = 2
            while fm.fileExists(atPath: dest.path) || reserved.contains(dest.path) {   // nunca pisa un archivo
                let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
                dest = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
                n += 1
            }
            reserved.insert(dest.path)
            moves.append(Move(from: url.path, to: dest.path))
        }
        return moves
    }

    static func perform(_ m: Move) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: URL(fileURLWithPath: m.to).deletingLastPathComponent(),
                                withIntermediateDirectories: true)
        return (try? fm.moveItem(atPath: m.from, toPath: m.to)) != nil
    }

    static func saveLog(_ done: [Move]) {
        if let data = try? JSONEncoder().encode(done) { try? data.write(to: logURL) }
    }

    static var canUndo: Bool { FileManager.default.fileExists(atPath: logURL.path) }

    /// Devuelve cada archivo a su lugar y borra las carpetas que quedaron vacías.
    static func undo() -> (ok: Int, failed: Int) {
        let fm = FileManager.default
        guard let data = try? Data(contentsOf: logURL),
              let moves = try? JSONDecoder().decode([Move].self, from: data) else { return (0, 0) }
        var ok = 0, failed = 0
        for m in moves.reversed() {
            if fm.fileExists(atPath: m.to) && !fm.fileExists(atPath: m.from),
               (try? fm.moveItem(atPath: m.to, toPath: m.from)) != nil { ok += 1 } else { failed += 1 }
        }
        // Solo las carpetas por tipo que creó el orden, al lado de donde estaban los archivos. Nunca una carpeta
        // que elegiste como destino en "Sobre ti" (por ejemplo ~/Pictures), aunque quede vacía.
        let created = Set(moves.compactMap { m -> String? in
            let dir = URL(fileURLWithPath: m.to).deletingLastPathComponent()
            return dir.deletingLastPathComponent().path == URL(fileURLWithPath: m.from).deletingLastPathComponent().path ? dir.path : nil
        })
        for dir in created {
            let rest = (try? fm.contentsOfDirectory(atPath: dir))?.filter { $0 != ".DS_Store" } ?? ["?"]
            if rest.isEmpty { try? fm.removeItem(atPath: dir) }
        }
        try? fm.removeItem(at: logURL)
        return (ok, failed)
    }
}
