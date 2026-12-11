import Cocoa

let U: CGFloat = 3.5               // tamaño de un "pixel" (antes 5)
let W: CGFloat = 16 * U            // ancho de la ventana
let H: CGFloat = 26 * U            // alto (incluye espacio para el globo de texto)
let orange = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
let ink = NSColor(srgbRed: 0.10, green: 0.09, blue: 0.08, alpha: 1)

enum Mood { case lounge, chase, scared, held, happy, watch, clean }
let reactRadius: CGFloat = 150                  // distancia (px) a la que reacciona al cursor
enum Activity { case walking, phone, book, nap, look, play }   // qué hace en su esquina o paseando (look = mira alrededor, play = saltitos)
enum Media { case none, music, video }

/// Botonera de Ajustes → Modelo: Haiku · bajo · medio · alto · Sonnet.
/// Con Haiku, los textos largos igual pasan a Sonnet (regla 4). Con Sonnet, todo va a Sonnet.
enum ModelPrefs {
    static let efforts: [(id: String, label: String)] = [("low", "Bajo"), ("medium", "Medio"), ("high", "Alto")]
    static var sonnet: Bool {
        get { UserDefaults.standard.bool(forKey: "modeloSonnet") }
        set { UserDefaults.standard.set(newValue, forKey: "modeloSonnet") }
    }
    static var effort: String {
        get { UserDefaults.standard.string(forKey: "esfuerzo").flatMap { e in efforts.contains { $0.id == e } ? e : nil } ?? "medium" }
        set { UserDefaults.standard.set(newValue, forKey: "esfuerzo") }
    }
    static var effortLabel: String { efforts.first { $0.id == effort }?.label ?? "Medio" }
    /// El modelo que pidió quien llama, salvo que hayas elegido Sonnet
    static func model(_ requested: String) -> String { sonnet ? "sonnet" : requested }
    static var title: String { (sonnet ? "Sonnet" : "Haiku") + " · " + effortLabel.lowercased() }
}

/// Interruptor de la IA (clic derecho → Ajustes → IA). Apagado, todo funciona con reglas locales.
var aiEnabled: Bool {
    get { UserDefaults.standard.object(forKey: "aiEnabled") as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: "aiEnabled") }
}
