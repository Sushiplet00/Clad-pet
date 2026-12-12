import Cocoa

// MARK: - Mandar los archivos pesados a una tarjeta SD (con confirmación y deshacer)

enum Offload {
    /// icloud: está en una carpeta que iCloud sincroniza (Escritorio y Documentos en iCloud): al sacarlo del Mac
    /// también desaparece de iCloud en tus otros equipos, así que el plan lo avisa
    struct Item { let url: URL; let size: Int64; let root: String; let rootURL: URL; var icloud = false }
    struct Plan { let card: URL; let cardName: String; let items: [Item]; let tooBig: [Item]; let free: Int64; let threshold: Int64 }

    static var threshold: Int64 {
        get { let v = UserDefaults.standard.object(forKey: "sdThreshold") as? Int64; return v ?? 500 * 1_000_000 }
        set { UserDefaults.standard.set(newValue, forKey: "sdThreshold") }
    }
    static let presets: [Int64] = [100, 250, 500, 1_000, 2_000, 4_000].map { $0 * 1_000_000 }
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static var rootsOverride: [(name: String, url: URL)]?      // solo para pruebas
    /// Solo las carpetas vigiladas (antes eran fijas: Escritorio, Descargas, Documentos y Películas)
    static var roots: [(name: String, url: URL)] { rootsOverride ?? Organize.roots }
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
                if size >= threshold { items.append(Item(url: u, size: size, root: name, rootURL: root, icloud: r.isUbiquitousItem == true)) }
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
        let root = i.rootURL.standardizedFileURL.path
        let rel = String(i.url.standardizedFileURL.path.dropFirst(root.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var dest = card.appendingPathComponent("Clad").appendingPathComponent(i.root).appendingPathComponent(rel)
        let fm = FileManager.default
        if fm.fileExists(atPath: dest.path) {
            let base = dest.deletingPathExtension().lastPathComponent, ext = dest.pathExtension, dir = dest.deletingLastPathComponent()
            var n = 2
            repeat { dest = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"); n += 1 } while fm.fileExists(atPath: dest.path)
        }
        return dest
    }

    /// Compara los dos archivos byte por byte (antes solo se comparaba el tamaño). Lee de a 1 MB.
    static func sameContents(_ a: URL, _ b: URL) -> Bool {
        guard let ha = try? FileHandle(forReadingFrom: a), let hb = try? FileHandle(forReadingFrom: b) else { return false }
        defer { try? ha.close(); try? hb.close() }
        while true {
            let ok: Bool? = autoreleasepool {
                let da = try? ha.read(upToCount: 1 << 20), db = try? hb.read(upToCount: 1 << 20)
                if da != db { return false }
                if da == nil || da!.isEmpty { return true }
                return nil
            }
            if let ok { return ok }
        }
    }

    /// Copia, comprueba que quedó idéntico (tamaño y contenido) y recién ahí borra el original.
    /// Solo archivos de carpetas vigiladas.
    static func move(_ i: Item, card: URL) -> Move? {
        let fm = FileManager.default
        guard Watched.contains(i.url.deletingLastPathComponent()) else { return nil }
        let dest = destination(i, card: card)
        do {
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: i.url, to: dest)
            let copied = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? -1
            guard copied == i.size, sameContents(i.url, dest) else { try? fm.removeItem(at: dest); return nil }
            try fm.removeItem(at: i.url)
            return Move(from: i.url.path, to: dest.path)
        } catch {
            if !fm.fileExists(atPath: i.url.path) { return nil }      // por si acaso: nunca borrar sin copia
            if fm.fileExists(atPath: dest.path) && !fm.fileExists(atPath: i.url.path) { return nil }
            try? fm.removeItem(at: dest)
            return nil
        }
    }

    static var canUndo: Bool { History.canUndo([.sd]) }

    /// Trae de vuelta desde la tarjeta lo que movió (la tarjeta tiene que estar conectada). left = lo que falta.
    /// Igual que al mandar: copia, compara byte por byte y recién ahí lo borra de la tarjeta.
    static func bringBack(_ moves: [Move], progress: (Int) -> Void = { _ in }) -> (ok: Int, missing: Int, failed: Int, left: [Move]) {
        let fm = FileManager.default
        var left: [Move] = [], ok = 0, missing = 0, failed = 0
        for m in moves {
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
                guard copied == size, sameContents(URL(fileURLWithPath: m.to), back) else { try? fm.removeItem(at: back); failed += 1; left.append(m); continue }
                try fm.removeItem(atPath: m.to)
                ok += 1; progress(ok)
            } catch { failed += 1; left.append(m) }
        }
        return (ok, missing, failed, left)
    }
}
