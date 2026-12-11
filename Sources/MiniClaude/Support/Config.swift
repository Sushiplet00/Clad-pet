import Cocoa

let U: CGFloat = 3.5               // tamaño de un "pixel" (antes 5)
let W: CGFloat = 16 * U            // ancho de la ventana
let H: CGFloat = 26 * U            // alto (incluye espacio para el globo de texto)
let orange = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
let ink = NSColor(srgbRed: 0.10, green: 0.09, blue: 0.08, alpha: 1)

enum Mood { case lounge, chase, scared, held, happy, watch, clean }
let reactRadius: CGFloat = 150                  // distancia (px) a la que reacciona al cursor
enum Activity { case walking, phone, book, nap }      // qué hace en su esquina
enum Media { case none, music, video }

/// Interruptor de la IA (clic derecho → Ajustes → IA). Apagado, todo funciona con reglas locales.
var aiEnabled: Bool {
    get { UserDefaults.standard.object(forKey: "aiEnabled") as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: "aiEnabled") }
}
