import Cocoa
import Vision
import ImageIO
import UniformTypeIdentifiers

// MARK: - Lo que me enseñaste: categorías que creas tú con fotos de ejemplo, para ordenar imágenes
// Tú creas una categoría ("Recibos", "Capturas de Figma"…), le das unos ejemplos y, si quieres, una carpeta de destino.
// Al ordenar, Clad compara cada imagen suelta con tus ejemplos usando la visión de Apple EN ESTE MAC
// (VNGenerateImageFeaturePrintRequest: una "huella" de cómo se ve la imagen) y propone el plan; nada se mueve sin tu sí.
// Nada sale del Mac: ni las fotos ni las huellas. Las huellas no se guardan, se calculan cada vez.
//
// Todo lo guardado se puede leer en el Finder: ~/Library/Application Support/MiniClaude/aprendido/<Categoría>/
//   ejemplo-1.jpg, ejemplo-2.jpg…  copias chicas (512 px) de tus ejemplos
//   destino.txt                    la carpeta de destino, si elegiste una (una línea con la ruta)
// Borrar la carpeta = olvidar la categoría.
//
// Lo que hace bien: separar cosas que se ven bastante distintas (capturas, documentos y recibos, fotos de pantallas,
// paisajes, comida). Lo que hace mal: distinguir cosas parecidas entre sí (dos personas, dos perros atigrados).
// Por eso exige que la imagen se parezca más a una categoría que a las otras, y lo dudoso lo deja donde está.

enum Learned {
    struct Category {
        let name: String
        let folder: URL
        var examples: [URL]
        var dest: URL?
    }

    static let minExamples = 2
    static let maxExamples = 30
    static let thumbSize = 512
    static var dir: URL { supportDir.appendingPathComponent("aprendido") }

    static var all: [Category] {
        let fm = FileManager.default
        let folders = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        return folders.map { f in
            let ex = ((try? fm.contentsOfDirectory(at: f, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [])
                .filter { isImage($0) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            let line = (try? String(contentsOf: f.appendingPathComponent("destino.txt"), encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let dest = line.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            return Category(name: f.lastPathComponent, folder: f, examples: ex, dest: dest)
        }
    }

    /// Las que ya pueden usarse (con al menos `minExamples` ejemplos)
    static var ready: [Category] { all.filter { $0.examples.count >= minExamples } }

    /// Carpetas de destino que elegiste: cuentan como "escritas por ti" para Watched.allows
    static var destinations: [URL] { all.compactMap { $0.dest } }

    static func isImage(_ u: URL) -> Bool {
        UTType(filenameExtension: u.pathExtension.lowercased())?.conforms(to: .image) == true
    }

    // MARK: Crear, enseñar, olvidar

    enum Problem: Error { case badName, exists, cantWrite
        var message: String {
            switch self {
            case .badName: return "Ese nombre no sirve para una carpeta."
            case .exists: return "Ya tienes una categoría con ese nombre."
            case .cantWrite: return "No pude guardar en la carpeta de Clad."
            }
        }
    }

    static func create(_ raw: String) -> Result<Category, Problem> {
        guard let name = Organize.cleanFolderName(raw) else { return .failure(.badName) }
        let f = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: f.path) { return .failure(.exists) }
        guard (try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)) != nil else { return .failure(.cantWrite) }
        return .success(Category(name: name, folder: f, examples: [], dest: nil))
    }

    /// Guarda una copia chica de cada imagen. Devuelve cuántas guardó y cuáles no pudo leer.
    static func teach(_ urls: [URL], to c: Category) -> (added: Int, failed: [String]) {
        var n = (c.examples.compactMap { Int($0.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "ejemplo-", with: "")) }.max() ?? 0)
        var added = 0, failed: [String] = []
        for u in urls {
            guard c.examples.count + added < maxExamples else { failed.append(u.lastPathComponent + " (ya hay \(maxExamples))"); continue }
            guard isImage(u), let img = thumbnail(u) else { failed.append(u.lastPathComponent); continue }
            n += 1
            if writeJPEG(img, to: c.folder.appendingPathComponent("ejemplo-\(n).jpg")) { added += 1 } else { failed.append(u.lastPathComponent) }
        }
        return (added, failed)
    }

    static func setDestination(_ u: URL?, for c: Category) {
        let file = c.folder.appendingPathComponent("destino.txt")
        if let u = u { try? (u.standardizedFileURL.path + "\n").write(to: file, atomically: true, encoding: .utf8) }
        else { try? FileManager.default.removeItem(at: file) }
    }

    @discardableResult
    static func forget(_ c: Category) -> Bool { (try? FileManager.default.removeItem(at: c.folder)) != nil }

    @discardableResult
    static func forgetAll() -> Bool {
        guard FileManager.default.fileExists(atPath: dir.path) else { return true }
        return (try? FileManager.default.removeItem(at: dir)) != nil
    }

    // MARK: Visión (todo en este Mac)

    /// La imagen achicada (con la orientación de la cámara aplicada). Lee HEIC, JPEG, PNG… con ImageIO.
    static func thumbnail(_ u: URL, max: Int = thumbSize) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: max]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    static func writeJPEG(_ img: CGImage, to u: URL) -> Bool {
        guard let d = CGImageDestinationCreateWithURL(u as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(d, img, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(d)
    }

    static func featurePrint(_ u: URL) -> VNFeaturePrintObservation? {
        guard let img = thumbnail(u) else { return nil }
        let req = VNGenerateImageFeaturePrintRequest()
        do { try VNImageRequestHandler(cgImage: img, options: [:]).perform([req]) } catch { return nil }
        return req.results?.first
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float? {
        var d: Float = 0
        do { try a.computeDistance(&d, to: b) } catch { return nil }
        return d
    }

    // MARK: Plan

    struct Outcome { var groups: [Organize.Group] = []; var unsure = 0; var images = 0; var unreadable = 0 }

    /// Compara cada imagen suelta con los ejemplos. Lento (unos 50-100 ms por imagen): llamar fuera del hilo principal.
    /// Regla para aceptar: la distancia a la categoría más cercana tiene que caer dentro de lo que se separan tus propios
    /// ejemplos entre sí (con un 25 % de holgura) y ser al menos un 15 % menor que la de la segunda categoría.
    static func plan(_ files: [URL], categories: [Category]) -> Outcome {
        struct Known { let c: Category; let prints: [VNFeaturePrintObservation]; let limit: Float }
        var known: [Known] = []
        for c in categories {
            let prints = c.examples.compactMap(featurePrint)
            guard prints.count >= minExamples else { continue }
            var far: Float = 0
            for i in 0..<prints.count { for j in (i + 1)..<prints.count { far = max(far, distance(prints[i], prints[j]) ?? 0) } }
            known.append(Known(c: c, prints: prints, limit: far * 1.25))
        }
        var r = Outcome()
        guard !known.isEmpty else { return r }
        var buckets: [String: [URL]] = [:]
        for f in files where isImage(f) {
            r.images += 1
            guard let p = featurePrint(f) else { r.unreadable += 1; continue }
            let scored = known.map { k -> (Known, Float) in (k, k.prints.compactMap { distance(p, $0) }.min() ?? .infinity) }
                .sorted { $0.1 < $1.1 }
            guard let best = scored.first, best.1 <= best.0.limit,
                  scored.count < 2 || best.1 <= scored[1].1 * 0.85 else { r.unsure += 1; continue }
            // Si ya está en su destino, no se mueve
            if let d = best.0.c.dest, Watched.norm(f.deletingLastPathComponent()) == Watched.norm(d) { continue }
            buckets[best.0.c.name, default: []].append(f)
        }
        r.groups = known.compactMap { k in
            buckets[k.c.name].map { Organize.Group(name: k.c.dest == nil ? k.c.name : "→ " + k.c.name, files: $0, dest: k.c.dest) }
        }
        return r
    }

    // MARK: Pedido por chat

    /// "ordena las fotos con lo que te enseñé", "separa las imágenes según lo que aprendiste"
    static func isRequest(_ q: String) -> Bool {
        let f = FileSearch.fold(q)
        let verb = ["ordena", "organiz", "separa", "clasific", "acomoda"].contains { f.contains($0) }
        return verb && ["te ense", "lo que aprend", "lo aprendido", "mis categorias", "por categoria"].contains { f.contains($0) }
    }
}
