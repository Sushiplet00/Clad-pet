import Cocoa

// MARK: - Ordenar el escritorio en carpetas por tipo (con deshacer)

struct Move: Codable { let from: String; let to: String }

enum Tidy {
    static var desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")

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
    /// Primero tus reglas (reglas.txt); lo que no calza con ninguna va a su carpeta por tipo.
    /// Solo en carpetas vigiladas: si no lo está, lanza Watched.NotWatched y no se mueve nada.
    static func plan(in root: URL? = nil) throws -> [Move] {
        let desktop = root ?? Tidy.desktop
        guard Watched.contains(desktop) else { throw Watched.NotWatched(folder: desktop) }
        let fm = FileManager.default
        let items = try fm.contentsOfDirectory(at: desktop, includingPropertiesForKeys: [.isDirectoryKey],
                                               options: [.skipsHiddenFiles])
        var reserved = Set<String>()
        var moves: [Move] = []
        for url in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { continue }
            if root != nil && Profile.categories.contains(url.deletingLastPathComponent().lastPathComponent) { continue }
            let folder: URL
            if let rule = Rules.rule(for: url) {
                if Watched.norm(rule.dest) == Watched.norm(desktop) { continue }       // la regla dice que se queda aquí
                folder = rule.dest
            } else {
                let cat = category(url)
                folder = (root == nil ? Profile.destination(for: cat) : nil) ?? desktop.appendingPathComponent(cat)
            }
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

    /// Mueve uno. Revisa justo antes: carpeta vigilada (o destino tuyo), el original sigue ahí y el destino está libre.
    /// Las carpetas que crea quedan en `created` para borrarlas al deshacer si quedan vacías.
    static func perform(_ m: Move, created: inout Set<String>) -> Bool {
        let fm = FileManager.default
        guard Watched.allows(m), fm.fileExists(atPath: m.from), !fm.fileExists(atPath: m.to) else { return false }
        var dir = URL(fileURLWithPath: m.to).deletingLastPathComponent()
        var missing: [String] = []
        while !fm.fileExists(atPath: dir.path) && dir.path != "/" { missing.append(dir.path); dir = dir.deletingLastPathComponent() }
        if !missing.isEmpty {
            guard (try? fm.createDirectory(at: URL(fileURLWithPath: m.to).deletingLastPathComponent(),
                                           withIntermediateDirectories: true)) != nil else { return false }
            created.formUnion(missing)
        }
        return (try? fm.moveItem(atPath: m.from, toPath: m.to)) != nil
    }

    /// Para los registros viejos (antes no se anotaba qué carpetas creó): las carpetas por tipo al lado de los originales.
    /// Nunca una carpeta que elegiste como destino en "Sobre ti" (por ejemplo ~/Pictures).
    static func guessCreated(_ moves: [Move]) -> [String] {
        Array(Set(moves.compactMap { m -> String? in
            let dir = URL(fileURLWithPath: m.to).deletingLastPathComponent()
            return dir.deletingLastPathComponent().path == URL(fileURLWithPath: m.from).deletingLastPathComponent().path ? dir.path : nil
        }))
    }

    /// ¿Este movimiento fue por una de tus reglas?
    static func byRule(_ m: Move) -> Bool {
        let dir = Watched.norm(URL(fileURLWithPath: m.to).deletingLastPathComponent())
        return Rules.current.rules.contains { Watched.inside(dir, Watched.norm($0.dest)) }
    }
}
