import Cocoa

/// Carpeta donde guarda los registros para deshacer (fuera de la app, para no romper su firma)
let supportDir: URL = {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let d = base.appendingPathComponent("Clad")
    Legacy.moveFolder(from: base.appendingPathComponent(Legacy.folder), to: d)
    try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    return d
}()

/// La app se llamó MiniClaude (bundle id local.miniclaude, carpeta …/Application Support/MiniClaude) hasta 2026-12-13.
/// Esto trae los ajustes y los archivos de ese nombre al nuevo la primera vez que abre Clad. Nada se borra:
/// las preferencias viejas quedan donde estaban y los archivos solo cambian de carpeta.
enum Legacy {
    static let bundleID = "local.miniclaude"
    static let folder = "MiniClaude"
    static let migratedKey = "migradoDesdeMiniClaude"

    /// Copia las preferencias viejas (color, IA, radio, ciudad, carpetas vigiladas…) sin pisar las que ya existan.
    static func migrateDefaults() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: migratedKey) else { return }
        if Bundle.main.bundleIdentifier != bundleID, let old = d.persistentDomain(forName: bundleID) {
            for (k, v) in old where d.object(forKey: k) == nil { d.set(v, forKey: k) }
            hadOldApp = true
        }
        d.set(true, forKey: migratedKey)
    }

    /// true si en este arranque se trajeron ajustes de MiniClaude (para avisar lo de abrir al iniciar sesión)
    static var hadOldApp = false

    /// Mueve la carpeta vieja a la nueva. Si las dos existen, mueve solo lo que falte en la nueva.
    static func moveFolder(from old: URL, to new: URL) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: old.path, isDirectory: &isDir), isDir.boolValue else { return }
        if !fm.fileExists(atPath: new.path) {
            if (try? fm.moveItem(at: old, to: new)) != nil { return }
            try? fm.createDirectory(at: new, withIntermediateDirectories: true)
        }
        for name in (try? fm.contentsOfDirectory(atPath: old.path)) ?? [] {
            let to = new.appendingPathComponent(name)
            if !fm.fileExists(atPath: to.path) { try? fm.moveItem(at: old.appendingPathComponent(name), to: to) }
        }
        if let left = try? fm.contentsOfDirectory(atPath: old.path), left.allSatisfy({ $0 == ".DS_Store" }) {
            try? fm.removeItem(at: old)
        }
    }

    /// Cierra una copia de MiniClaude que siga abierta, para que no haya dos mascotas en pantalla
    static func quitOldApp() {
        for a in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) { a.terminate() }
    }
}
