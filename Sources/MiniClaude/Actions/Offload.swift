import Cocoa

// MARK: - Mandar los archivos pesados a una tarjeta SD (con confirmación y deshacer)

enum Offload {
    struct Item { let url: URL; let size: Int64; let root: String }
    struct Plan { let card: URL; let cardName: String; let items: [Item]; let tooBig: [Item]; let free: Int64; let threshold: Int64 }

    static var logURL: URL { Tidy.logURL.deletingLastPathComponent().appendingPathComponent("ultimo-sd.json") }
    static var threshold: Int64 {
        get { let v = UserDefaults.standard.object(forKey: "sdThreshold") as? Int64; return v ?? 500 * 1_000_000 }
        set { UserDefaults.standard.set(newValue, forKey: "sdThreshold") }
    }
    static let presets: [Int64] = [100, 250, 500, 1_000, 2_000, 4_000].map { $0 * 1_000_000 }
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static var roots: [(name: String, url: URL)] = [
        ("Escritorio", home.appendingPathComponent("Desktop")),
        ("Descargas", home.appendingPathComponent("Downloads")),
        ("Documentos", home.appendingPathComponent("Documents")),
        ("Películas", home.appendingPathComponent("Movies"))]
    static var volumesOverride: [URL]? = nil          // para pruebas

    static func human(_ b: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }

    /// Tarjetas o discos extraíbles donde se puede escribir (deja afuera los .dmg de solo lectura)
    static func cards() -> [(url: URL, name: String, free: Int64)] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsInternalKey,
                                      .volumeIsReadOnlyKey, .volumeAvailableCapacityKey, .volumeIsLocalKey]
        let vols = volumesOverride ?? FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return vols.compactMap { v in
            if volumesOverride != nil {
                let free = (try? v.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity ?? 0
                return (v, v.lastPathComponent, Int64(free))
            }
            guard let r = try? v.resourceValues(forKeys: Set(keys)), v.path != "/",
                  r.volumeIsReadOnly != true, r.volumeIsLocal != false,
                  r.volumeIsRemovable == true || r.volumeIsEjectable == true || r.volumeIsInternal == false else { return nil }
            return (v, r.volumeName ?? v.lastPathComponent, Int64(r.volumeAvailableCapacity ?? 0))
        }
    }

    /// FAT32 (lo típico en tarjetas SD) no acepta archivos de 4 GB o más
    static func isFAT(_ v: URL) -> Bool {
        var st = statfs()
        guard statfs(v.path, &st) == 0 else { return false }
        let name = withUnsafeBytes(of: st.f_fstypename) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return name == "msdos"
    }

    /// Lee un número de MB/GB del mensaje ("más de 1 GB", "de 200 mb")
    static func parseThreshold(_ s: String) -> Int64? {
        let re = try! NSRegularExpression(pattern: "(\\d+(?:[.,]\\d+)?)\\s*(gb|g|mb|m)\\b", options: .caseInsensitive)
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)),
              let n = Double(ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")) else { return nil }
        let unit = ns.substring(with: m.range(at: 2)).lowercased()
        return Int64(n * (unit.hasPrefix("g") ? 1_000_000_000 : 1_000_000))
    }

    static func isRequest(_ s: String) -> Bool {
        let f = FileSearch.fold(s)
        let sd = f.contains("sd") || f.contains("tarjeta") || f.contains("pendrive") || f.contains("disco externo")
        let verb = ["mand", "mueve", "move", "pasa", "envi", "lleva", "guarda", "libera", "pesad"].contains { f.contains($0) }
        return sd && verb && !f.contains("trae") && !f.contains("devuelv") && !f.contains("deshac") && !f.contains("deshaz")
    }

    static func isUndoRequest(_ s: String) -> Bool {
        let f = FileSearch.fold(s)
        return (f.contains("sd") || f.contains("tarjeta")) && (f.contains("trae") || f.contains("devuelv") || f.contains("deshac") || f.contains("deshaz"))
    }

    enum Fail: Error { case msg(String) }
    static func plan() -> Result<Plan, Fail> {
        let cs = cards()
        guard let card = cs.max(by: { $0.free < $1.free }) else {
            return .failure(.msg("No veo ninguna tarjeta SD ni disco externo conectado. Conéctala y vuelve a pedírmelo."))
        }
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .isUbiquitousItemKey,
                                      .ubiquitousItemDownloadingStatusKey]
        var items: [Item] = []
        for (name, root) in roots where fm.fileExists(atPath: root.path) {
            guard let en = fm.enumerator(at: root, includingPropertiesForKeys: keys,
                                         options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var seen = 0
            for case let u as URL in en {
                seen += 1; if seen > 200_000 { break }
                guard let r = try? u.resourceValues(forKeys: Set(keys)), r.isRegularFile == true else { continue }
                // en iCloud y sin descargar: no está realmente en el Mac, no libera espacio
                if r.isUbiquitousItem == true && r.ubiquitousItemDownloadingStatus != .current { continue }
                let size = Int64(r.fileSize ?? 0)
                if size >= threshold { items.append(Item(url: u, size: size, root: name)) }
            }
        }
        items.sort { $0.size > $1.size }
        var tooBig: [Item] = []
        if isFAT(card.url) {
            tooBig = items.filter { $0.size >= 4_294_967_295 }
            items = items.filter { $0.size < 4_294_967_295 }
        }
        // que quepa en la tarjeta (deja 100 MB libres)
        var fit: [Item] = [], used: Int64 = 0
        for i in items where used + i.size <= card.free - 100_000_000 { fit.append(i); used += i.size }
        return .success(Plan(card: card.url, cardName: card.name, items: fit, tooBig: tooBig + items.filter { i in !fit.contains { $0.url == i.url } },
                             free: card.free, threshold: threshold))
    }

    /// Dónde queda en la tarjeta: SD/Mini Claude/Descargas/subcarpeta/archivo
    static func destination(_ i: Item, card: URL) -> URL {
        let root = roots.first { $0.name == i.root }!.url.standardizedFileURL.path
        let rel = String(i.url.standardizedFileURL.path.dropFirst(root.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var dest = card.appendingPathComponent("Mini Claude").appendingPathComponent(i.root).appendingPathComponent(rel)
        let fm = FileManager.default
        if fm.fileExists(atPath: dest.path) {
            let base = dest.deletingPathExtension().lastPathComponent, ext = dest.pathExtension, dir = dest.deletingLastPathComponent()
            var n = 2
            repeat { dest = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"); n += 1 } while fm.fileExists(atPath: dest.path)
        }
        return dest
    }

    /// Copia, comprueba que quedó entero y recién ahí borra el original
    static func move(_ i: Item, card: URL) -> Move? {
        let fm = FileManager.default
        let dest = destination(i, card: card)
        do {
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: i.url, to: dest)
            let copied = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? -1
            guard copied == i.size else { try? fm.removeItem(at: dest); return nil }
            try fm.removeItem(at: i.url)
            return Move(from: i.url.path, to: dest.path)
        } catch {
            if !fm.fileExists(atPath: i.url.path) { return nil }      // por si acaso: nunca borrar sin copia
            if fm.fileExists(atPath: dest.path) && !fm.fileExists(atPath: i.url.path) { return nil }
            try? fm.removeItem(at: dest)
            return nil
        }
    }

    static func saveLog(_ moves: [Move]) {
        var all = loadLog()
        all.append(contentsOf: moves)
        if let d = try? JSONEncoder().encode(all) { try? d.write(to: logURL) }
    }

    static func loadLog() -> [Move] {
        guard let d = try? Data(contentsOf: logURL) else { return [] }
        return (try? JSONDecoder().decode([Move].self, from: d)) ?? []
    }

    static var canUndo: Bool { !loadLog().isEmpty }

    /// Trae de vuelta desde la tarjeta lo que movió (la tarjeta tiene que estar conectada)
    static func undo(progress: (Int) -> Void = { _ in }) -> (ok: Int, missing: Int, failed: Int) {
        let fm = FileManager.default
        var left: [Move] = [], ok = 0, missing = 0, failed = 0
        for m in loadLog() {
            guard fm.fileExists(atPath: m.to) else { missing += 1; left.append(m); continue }
            var back = URL(fileURLWithPath: m.from)
            if fm.fileExists(atPath: back.path) {
                let base = back.deletingPathExtension().lastPathComponent, ext = back.pathExtension, dir = back.deletingLastPathComponent()
                var n = 2
                repeat { back = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"); n += 1 } while fm.fileExists(atPath: back.path)
            }
            do {
                try fm.createDirectory(at: back.deletingLastPathComponent(), withIntermediateDirectories: true)
                let size = (try? fm.attributesOfItem(atPath: m.to)[.size] as? Int64) ?? -2
                try fm.copyItem(atPath: m.to, toPath: back.path)
                let copied = (try? fm.attributesOfItem(atPath: back.path)[.size] as? Int64) ?? -1
                guard copied == size else { try? fm.removeItem(at: back); failed += 1; left.append(m); continue }
                try fm.removeItem(atPath: m.to)
                ok += 1; progress(ok)
            } catch { failed += 1; left.append(m) }
        }
        if left.isEmpty { try? fm.removeItem(at: logURL) }
        else if let d = try? JSONEncoder().encode(left) { try? d.write(to: logURL) }
        return (ok, missing, failed)
    }
}
