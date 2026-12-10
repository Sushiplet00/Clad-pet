import Cocoa

/// Carpeta donde guarda los registros para deshacer (fuera de la app, para no romper su firma)
let supportDir: URL = {
    let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiniClaude")
    try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    return d
}()
