import Cocoa

// MARK: - Limpiar la caché (~/Library/Caches), sin tocar la de Apple ni la de apps abiertas

enum CacheClean {
    struct Entry { let url: URL; let name: String; let size: Int64 }
    static var root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches")
    /// Carpetas del propio macOS: se regeneran solas y algunas las usan procesos que siempre están corriendo
    static let appleNames: Set<String> = ["CloudKit", "FamilyCircle", "GameKit", "GeoServices", "PassKit", "SiriEntityCache",
        "Animoji", "TrickPlay", "askpermissiond", "SharedImageCache", "LSMImageCache", "AMSDataMigratorTool",
        "AppSubscriptionsConfiguration", "AudioUnitCache", "ARFileCache", "JetPackCache", "TemporaryItems", "Temp",
        "Metadata", "storeassetd", "storedownloadd", "familycircled", "Siri", "Weather", "Maps", "Mail"]

    static func size(of u: URL) -> Int64 {
        guard let en = FileManager.default.enumerator(at: u, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var t: Int64 = 0
        for case let f as URL in en {
            if let r = try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]), r.isRegularFile == true {
                t += Int64(r.totalFileAllocatedSize ?? 0)
            }
        }
        return t
    }

    static func fold(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// ¿Esta carpeta es de una app que está abierta ahora?
    static func belongsToRunning(_ name: String, running: [(id: String, name: String)]) -> String? {
        let n = name.lowercased(), fn = fold(name)
        for r in running {
            let id = r.id.lowercased(), an = fold(r.name)
            if !id.isEmpty && (n == id || n.hasPrefix(id + ".") || id.hasPrefix(n + ".")) { return r.name }
            if an.count >= 4 && (fn == an || fn.hasPrefix(an) || an.hasPrefix(fn) && fn.count >= 4) { return r.name }
        }
        return nil
    }

    static func runningApps() -> [(id: String, name: String)] {
        var list = NSWorkspace.shared.runningApplications.map { ($0.bundleIdentifier ?? "", $0.localizedName ?? "") }
        list.append(("", "claude"))                   // el comando claude que usa el chat
        return list
    }

    static func plan() -> (clean: [Entry], skipped: [(name: String, app: String, size: Int64)]) {
        let fm = FileManager.default
        let running = runningApps()
        var clean: [Entry] = [], skipped: [(String, String, Int64)] = []
        for u in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey])) ?? [] {
            let name = u.lastPathComponent
            if name.hasPrefix(".") || name.lowercased().hasPrefix("com.apple.") || appleNames.contains(name) || ["Clad", "local.clad", "MiniClaude", "local.miniclaude"].contains(name) { continue }
            let sz = size(of: u)
            if sz < 1_000_000 { continue }
            if let app = belongsToRunning(name, running: running) { skipped.append((name, app, sz)); continue }
            clean.append(Entry(url: u, name: name, size: sz))
        }
        return (clean.sorted { $0.size > $1.size }, skipped.sorted { $0.2 > $1.2 })
    }

    /// Borra lo de adentro de cada carpeta (la carpeta queda, vacía); lo que esté protegido se salta
    static func run(_ entries: [Entry]) -> (freed: Int64, failed: Int) {
        let fm = FileManager.default
        var freed: Int64 = 0, failed = 0
        for e in entries {
            let before = size(of: e.url)
            for c in (try? fm.contentsOfDirectory(at: e.url, includingPropertiesForKeys: nil)) ?? [] {
                do { try fm.removeItem(at: c) } catch { failed += 1 }
            }
            freed += max(0, before - size(of: e.url))
        }
        return (freed, failed)
    }

    static func isRequest(_ s: String) -> Bool {
        let f = FileSearch.fold(s)
        return (f.contains("cache") || f.contains("cach")) && ["borra", "limpi", "elimin", "vaci", "libera", "quita", "saca"].contains { f.contains($0) }
    }
}
