import Cocoa

// MARK: - Personajes intercambiables (Ajustes → Apariencia → Personaje)
//
// Clad viene con un solo personaje, el de siempre, dibujado en código (Pet/PetDrawing.swift). Los demás se cargan
// desde una carpeta del usuario y NO viven en el repositorio: así un personaje propio no se publica ni se pierde al
// actualizar Clad.
//
//   ~/Library/Application Support/MiniClaude/personajes/<Nombre>/
//       personaje.json     nombre, colores, si acepta el color elegido y cómo lleva los objetos (ver abajo)
//       quieto.txt         una pose: pixel art en texto (o quieto.png, o quieto-1.png, quieto-2.png… para animar)
//       caminando.txt      …una por cada pose que quieras dibujar (los nombres están en PetPose)
//
// Si al personaje le falta una pose, se usa la más parecida que sí tenga (PetPose.fallback) y, al final, "quieto".
// Solo "quieto" es obligatoria. Los objetos (escoba, pincel, laptop, caja, gorro, audífonos, telaraña, paracaídas…)
// son de Clad, no del personaje: se dibujan encima de cualquiera, en el mismo lugar.
//
// La grilla es la misma de Clad: 19 de ancho y 26 de alto. La fila de abajo de cada pose queda en y 1 (donde Clad tiene
// los pies; y 0 es la sombra) y se centra a lo ancho. Para que los objetos calcen, el cuerpo debería caber más o menos
// en x 5…13, y 1…11, como Clad.
//
// personaje.json (todo opcional menos el nombre):
//   {
//     "nombre": "Mi personaje",
//     "aceptaColor": false,          // true: la "o" del dibujo toma el color de Ajustes → Apariencia → Color
//     "cuerpo": "#F4F1EA",           // con aceptaColor false: el color de la "o" (también tiñe la pill y los globos)
//     "ojos": "#1A1714",             // color de la "e"
//     "patas": "#C9C4BA",            // color de la "p" (si falta, el cuerpo un poco más oscuro)
//     "colores": {"k": "#1A1714"},   // otras letras que uses en los .txt
//     "objetos": "flotan",           // "manos": los sostiene con las manos · "flotan": sin brazos, flotan a su lado
//     "cabeza": 11,                  // fila donde termina la cabeza (para el gorro, los audífonos y la telaraña)
//     "cuadrosPorSegundo": 4,        // velocidad de las poses con varios cuadros
//     "conObjeto": ["laptop"],       // poses que ya traen su objeto dibujado: ahí no se pone el de Clad
//     "mira": "izquierda",           // si el dibujo mira a un lado: se da vuelta hacia el puntero
//     "pixel": 0.5                   // 0,5: cada pixel del dibujo mide medio pixel de Clad (dibujos de hasta 38 de ancho)
//   }
//
// Pose en .txt: una fila por línea, de arriba hacia abajo. "." o espacio = vacío, "o" cuerpo, "p" patas, "e" ojos,
// y las letras de "colores". Varias poses de animación van en el mismo archivo separadas por una línea en blanco.
// Pose en .png: un pixel de la imagen = un pixel de Clad; lo transparente queda vacío.

/// Las poses que un personaje puede dibujar. El nombre (rawValue) es el del archivo.
enum PetPose: String, CaseIterable {
    case idle = "quieto", blink = "parpadeo", walk = "caminando", trot = "trote", sit = "sentado"
    case happy = "feliz", scared = "susto", held = "en-la-mano", catching = "damelo", hop = "saltito"
    case phone = "celular", book = "libro", laptop = "laptop", music = "musica", dj = "dj", camera = "camara"
    case nap = "siesta", sleep = "durmiendo"
    case sweep = "barriendo", brush = "pincel", trash = "papelera", box = "caja", rope = "cuerda"
    case climb = "trepando", parachute = "paracaidas"

    /// La pose que se usa si el personaje no tiene esta. Siempre termina en "quieto".
    var fallback: PetPose? {
        switch self {
        case .idle: return nil
        case .blink, .walk, .sit, .happy, .scared, .sweep, .brush, .trash, .box: return .idle
        case .trot: return .walk
        case .held: return .scared
        case .catching, .hop: return .happy
        case .climb, .parachute: return .catching
        case .rope: return .hop
        case .phone, .book, .laptop, .music, .camera, .sleep: return .sit
        case .dj: return .music
        case .nap: return .sleep
        }
    }
}

/// Un personaje: el de siempre (dibujado en código) o uno cargado de una carpeta
final class PetCharacter {
    /// Cómo lleva los objetos: con las manos (Clad) o flotando a su lado (un cuerpo sin brazos)
    enum Hold: String { case hands = "manos", floating = "flotan" }

    /// De qué color es cada pixel de una pose: los tres primeros siguen la paleta (la elegida o la fija del personaje)
    enum Ink { case body, legs, eyes, fixed(NSColor) }

    /// Un cuadro: pixeles de abajo hacia arriba (fila 0 = la de los pies)
    struct Frame {
        let width: Int, height: Int
        let pixels: [Ink?]
        func at(_ x: Int, _ y: Int) -> Ink? { pixels[y * width + x] }
    }

    let id: String
    let name: String
    /// true: toma el color de Ajustes → Apariencia → Color. false: usa sus propios colores (palette).
    let acceptsColor: Bool
    let hold: Hold
    /// Fila donde termina la cabeza, de pie y despierto
    let headTop: CGFloat
    let fps: Double
    /// Colores propios, para los que no aceptan el color elegido
    let palette: PetLook.Palette?
    /// nil = el de siempre, dibujado en código
    let folder: URL?
    let poses: [PetPose: [Frame]]
    /// Poses que el personaje dibujó con su propio objeto (por ejemplo una máquina de escribir en vez de la laptop):
    /// en esas no se pone el objeto de Clad encima
    var ownProps: Set<PetPose> = []
    /// Dibujado mirando a la izquierda: se da vuelta cuando el puntero está a su derecha
    var facesLeft = false
    /// Cuánto mide un pixel del dibujo en pixeles de Clad: 0,5 deja usar dibujos del doble de detalle (hasta 38 de ancho)
    var pixel: CGFloat = 1

    var builtIn: Bool { folder == nil }

    init(id: String, name: String, acceptsColor: Bool, hold: Hold, headTop: CGFloat, fps: Double,
         palette: PetLook.Palette?, folder: URL?, poses: [PetPose: [Frame]]) {
        self.id = id; self.name = name; self.acceptsColor = acceptsColor; self.hold = hold; self.headTop = headTop
        self.fps = fps; self.palette = palette; self.folder = folder; self.poses = poses
    }

    /// El de siempre: lo dibuja PetDrawing.swift entero, con manos y con el color que elijas
    static let clad = PetCharacter(id: "clad", name: "Clad", acceptsColor: true, hold: .hands, headTop: 11, fps: 4,
                                   palette: nil, folder: nil, poses: [:])

    // MARK: Elegido

    static var folderURL: URL { supportDir.appendingPathComponent("personajes", isDirectory: true) }

    /// Los disponibles: Clad primero, después los de la carpeta en orden alfabético
    private(set) static var all: [PetCharacter] = [clad] + loadFolder()
    /// Los que tienen una carpeta pero no se pudieron leer (nombre de carpeta → por qué)
    private(set) static var problems: [(String, String)] = []

    static var currentID: String {
        get { UserDefaults.standard.string(forKey: "personaje") ?? "clad" }
        set { UserDefaults.standard.set(newValue, forKey: "personaje"); cached = nil; PetLook.paletteChanged() }
    }
    private static var cached: PetCharacter?
    /// Si el elegido ya no está (borraste su carpeta), vuelve a Clad sin olvidar la elección
    static var current: PetCharacter {
        if let c = cached { return c }
        let c = all.first { $0.id == currentID } ?? clad
        cached = c
        return c
    }

    /// Vuelve a mirar la carpeta (al abrir Ajustes → Apariencia): así un personaje nuevo aparece sin reiniciar
    static func reload() {
        all = [clad] + loadFolder()
        cached = nil
        PetLook.paletteChanged()
    }

    /// Crea la carpeta con un LEEME la primera vez y la muestra en el Finder
    static func revealFolder() {
        let fm = FileManager.default
        try? fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
        let readme = folderURL.appendingPathComponent("LEEME.txt")
        if !fm.fileExists(atPath: readme.path) { try? readmeText.write(to: readme, atomically: true, encoding: .utf8) }
        NSWorkspace.shared.activateFileViewerSelecting([readme])
    }

    // MARK: Poses

    /// La pose que de verdad se dibuja: la pedida o, si no la tiene, la más parecida
    func resolve(_ pose: PetPose) -> PetPose {
        var p = pose
        while poses[p] == nil, let next = p.fallback { p = next }
        return p
    }

    /// Las poses que no dibujó (se ven con otra)
    var missing: [PetPose] { builtIn ? [] : PetPose.allCases.filter { poses[$0] == nil } }

    func frame(_ pose: PetPose, t: Double) -> Frame? {
        guard let frames = poses[resolve(pose)], !frames.isEmpty else { return nil }
        return frames[Int(t * fps) % frames.count]
    }

    /// El ícono del menú radial ("o" cuerpo, "e" ojos, "#" tinta), sacado de su pose "quieto"
    var miniIcon: [String] {
        guard !builtIn, let f = poses[.idle]?.first else { return PetLook.miniIcon }
        var minX = f.width, maxX = -1, minY = f.height, maxY = -1
        for y in 0..<f.height { for x in 0..<f.width where f.at(x, y) != nil {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        guard maxX >= 0 else { return PetLook.miniIcon }
        let body = palette?.body ?? PetLook.body
        return (minY...maxY).reversed().map { y in
            String((minX...maxX).map { x -> Character in
                switch f.at(x, y) {
                case nil: return "."
                case .body?, .legs?: return "o"
                case .eyes?: return "e"
                case .fixed(let c)?: return PetCharacter.contrast(c, body) > 0.35 ? "#" : "o"
                }
            })
        }
    }

    static func luminance(_ c: NSColor) -> CGFloat {
        guard let s = c.usingColorSpace(.sRGB) else { return 0.5 }
        return 0.2126 * s.redComponent + 0.7152 * s.greenComponent + 0.0722 * s.blueComponent
    }
    static func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat { abs(luminance(a) - luminance(b)) }

    // MARK: Leer la carpeta

    private static func loadFolder() -> [PetCharacter] {
        problems = []
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: [.isDirectoryKey],
                                                     options: [.skipsHiddenFiles]) else { return [] }
        var out: [PetCharacter] = []
        for d in dirs.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
            guard (try? d.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
            switch load(d) {
            case .success(let c): out.append(c)
            case .failure(let e): problems.append((d.lastPathComponent, e.message))
            }
        }
        return out
    }

    struct LoadError: Error { let message: String }

    static func load(_ dir: URL) -> Result<PetCharacter, LoadError> {
        let jsonURL = dir.appendingPathComponent("personaje.json")
        var json: [String: Any] = [:]
        if let data = try? Data(contentsOf: jsonURL) {
            guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return .failure(LoadError(message: "personaje.json no se pudo leer (¿falta una coma o una comilla?)"))
            }
            json = j
        }
        let name = (json["nombre"] as? String).map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
            ?? dir.lastPathComponent
        let accepts = json["aceptaColor"] as? Bool ?? false
        let hold = (json["objetos"] as? String).flatMap { Hold(rawValue: $0.lowercased()) } ?? .floating
        let headTop = CGFloat((json["cabeza"] as? NSNumber)?.doubleValue ?? 11)
        let fps = max(1, min(24, (json["cuadrosPorSegundo"] as? NSNumber)?.doubleValue ?? 4))

        // Colores propios (si no acepta el elegido) y las letras extra
        let bodyColor = (json["cuerpo"] as? String).flatMap(color) ?? NSColor(white: 0.96, alpha: 1)
        let eyeColor = (json["ojos"] as? String).flatMap(color) ?? ink
        let palette: PetLook.Palette? = accepts ? nil
            : PetLook.Palette(id: "personaje", name: name, body: bodyColor, eyes: eyeColor,
                              legsOverride: (json["patas"] as? String).flatMap(color))
        var letters: [Character: NSColor] = [:]
        for (k, v) in json["colores"] as? [String: String] ?? [:] {
            if let ch = k.first, k.count == 1, let c = color(v) { letters[ch] = c }
        }

        var poses: [PetPose: [Frame]] = [:]
        for pose in PetPose.allCases {
            let frames = readPose(pose.rawValue, in: dir, letters: letters)
            if !frames.isEmpty { poses[pose] = frames }
        }
        guard poses[.idle] != nil else {
            return .failure(LoadError(message: "falta la pose obligatoria quieto.txt o quieto.png"))
        }
        let c = PetCharacter(id: "carpeta:" + dir.lastPathComponent, name: name, acceptsColor: accepts, hold: hold,
                             headTop: headTop, fps: fps, palette: palette, folder: dir, poses: poses)
        c.ownProps = Set((json["conObjeto"] as? [String] ?? []).compactMap { PetPose(rawValue: $0) })
        c.facesLeft = (json["mira"] as? String)?.lowercased() == "izquierda"
        c.pixel = (json["pixel"] as? NSNumber).map { $0.doubleValue == 0.5 ? 0.5 : 1 } ?? 1
        return .success(c)
    }

    /// quieto.txt, o quieto.png, o quieto-1.png, quieto-2.png…
    private static func readPose(_ base: String, in dir: URL, letters: [Character: NSColor]) -> [Frame] {
        let fm = FileManager.default
        let txt = dir.appendingPathComponent(base + ".txt")
        if let s = try? String(contentsOf: txt, encoding: .utf8) { return parseText(s, letters: letters) }
        let png = dir.appendingPathComponent(base + ".png")
        if fm.fileExists(atPath: png.path) { return parsePNG(png).map { [$0] } ?? [] }
        var frames: [Frame] = []
        var i = 1
        while i <= 12 {
            let u = dir.appendingPathComponent("\(base)-\(i).png")
            guard fm.fileExists(atPath: u.path), let f = parsePNG(u) else { break }
            frames.append(f); i += 1
        }
        return frames
    }

    /// Bloques de filas separados por líneas en blanco; cada bloque es un cuadro
    static func parseText(_ s: String, letters: [Character: NSColor]) -> [Frame] {
        var blocks: [[String]] = [[]]
        for raw in s.components(separatedBy: .newlines) {
            let line = raw.replacingOccurrences(of: "\t", with: " ")
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !(blocks.last?.isEmpty ?? true) { blocks.append([]) }
            } else if !line.hasPrefix("#!") {                    // "#!" al principio = comentario
                blocks[blocks.count - 1].append(line)
            }
        }
        return blocks.filter { !$0.isEmpty }.compactMap { rows in
            let w = min(40, rows.map { $0.count }.max() ?? 0), h = min(40, rows.count)
            guard w > 0 else { return nil }
            var px = [Ink?](repeating: nil, count: w * h)
            for (j, row) in rows.prefix(h).enumerated() {
                let y = h - 1 - j                                // la primera línea es la de arriba
                for (x, ch) in row.prefix(w).enumerated() {
                    switch ch {
                    case ".", " ": continue
                    case "o": px[y * w + x] = .body
                    case "p": px[y * w + x] = .legs
                    case "e": px[y * w + x] = .eyes
                    default: if let c = letters[ch] { px[y * w + x] = .fixed(c) }
                    }
                }
            }
            return Frame(width: w, height: h, pixels: px)
        }
    }

    static func parsePNG(_ url: URL) -> Frame? {
        guard let data = try? Data(contentsOf: url), let rep = NSBitmapImageRep(data: data) else { return nil }
        let w = min(40, rep.pixelsWide), h = min(40, rep.pixelsHigh)
        guard w > 0, h > 0 else { return nil }
        var px = [Ink?](repeating: nil, count: w * h)
        for j in 0..<h {
            for x in 0..<w {
                guard let c = rep.colorAt(x: x, y: j), c.alphaComponent >= 0.5 else { continue }
                px[(h - 1 - j) * w + x] = .fixed(c.withAlphaComponent(1))   // colorAt cuenta desde arriba
            }
        }
        return Frame(width: w, height: h, pixels: px)
    }

    static func color(_ hex: String) -> NSColor? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
                       blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    static let readmeText = """
    Personajes de Clad
    ==================

    Cada carpeta de aquí es un personaje. Aparece en Ajustes → Apariencia → Personaje.
    Lo que pongas aquí se queda en tu Mac: no es parte de Clad ni se sube a ningún lado.

    Una carpeta lleva:
      personaje.json   (opcional) nombre, colores y cómo lleva los objetos
      quieto.txt       la única pose obligatoria
      …y las poses que quieras dibujar. Las que falten se ven con la más parecida.

    Poses: quieto, parpadeo, caminando, trote, sentado, feliz, susto, en-la-mano, damelo, saltito,
    celular, libro, laptop, musica, dj, camara, siesta, durmiendo, barriendo, pincel, papelera, caja,
    cuerda, trepando, paracaidas.

    Pose en texto (.txt): una fila por línea, de arriba hacia abajo.
      .  vacío        o  cuerpo        p  patas        e  ojos
      otras letras: las que definas en "colores" dentro de personaje.json
    Para animar, pon varios dibujos en el mismo archivo separados por una línea en blanco.
    O en imagen: quieto.png (un pixel = un pixel de Clad), o quieto-1.png, quieto-2.png… para animar.

    La grilla mide 19 de ancho. La última fila del dibujo queda donde Clad tiene los pies.
    Para que la escoba, la laptop y los demás objetos calcen, el cuerpo debería medir unos 9 de ancho y 11 de alto.

    personaje.json de ejemplo:
    {
      "nombre": "Mi personaje",
      "aceptaColor": false,
      "cuerpo": "#F4F1EA",
      "ojos": "#1A1714",
      "colores": {"k": "#1A1714"},
      "objetos": "flotan",
      "cabeza": 11,
      "cuadrosPorSegundo": 4,
      "conObjeto": ["laptop"],
      "mira": "izquierda"
    }

    "objetos": "manos" si tu personaje tiene brazos para sostener la escoba o la caja; "flotan" si no tiene
    (los objetos flotan a su lado). "aceptaColor": true si quieres que la "o" tome el color de Ajustes.
    "conObjeto": las poses donde dibujaste el objeto tú (ahí Clad no pone el suyo encima).
    "mira": "izquierda" si tu dibujo mira a la izquierda: se da vuelta para mirar hacia el puntero.
    "pixel": 0.5 si dibujaste con el doble de detalle (hasta 38 de ancho): cada pixel mide la mitad.
    Para olvidar un personaje, borra su carpeta.
    """
}
