import Cocoa

// MARK: - Clima con Open-Meteo (gratis, sin clave, CC BY 4.0, uso no comercial). Según TRAVESURAS-CLIMA.md, 2026-12-11.
//
// Mi día → Clima (la ciudad la escribes tú; el geocoding de Open-Meteo la ubica). Se guarda solo la ciudad y sus
// coordenadas. Mañana (8 h): pronóstico de hoy, vale hasta las 12:00. Noche (21 h): el de mañana, vale hasta las 23:59. Si a esa hora estás escribiendo, presentando o lejos del Mac,
// espera la próxima pausa. No gasta el presupuesto del 💡 y sale aunque esté en "No molestar" (lo pediste tú).

enum Weather {
    struct City: Codable { let name: String; let detail: String; let lat: Double; let lon: Double }

    static var city: City? {
        get { UserDefaults.standard.data(forKey: "climaCiudad").flatMap { try? JSONDecoder().decode(City.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "climaCiudad") }
    }
    // Fijas: el de la mañana sale en la primera pausa entre las 8 y las 12, así que elegir 7 o 9 casi no cambiaba nada
    static let morningHour = 8
    static let nightHour = 21

    /// Busca la ciudad (hasta 5 candidatas)
    static func search(_ name: String, _ done: @escaping ([City]) -> Void) {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [.init(name: "name", value: name), .init(name: "count", value: "5"), .init(name: "language", value: "es")]
        get(c.url!) { json in
            let list = (json?["results"] as? [[String: Any]] ?? []).compactMap { r -> City? in
                guard let n = r["name"] as? String, let la = r["latitude"] as? Double, let lo = r["longitude"] as? Double else { return nil }
                let detail = [r["admin1"] as? String, r["country"] as? String].compactMap { $0 }.joined(separator: ", ")
                return City(name: n, detail: detail, lat: la, lon: lo)
            }
            done(list)
        }
    }

    /// Pronóstico de hoy (day 0) o mañana (day 1) en una frase
    static func forecast(_ city: City, day: Int, _ done: @escaping (String?) -> Void) {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [.init(name: "latitude", value: String(format: "%.3f", city.lat)),
                        .init(name: "longitude", value: String(format: "%.3f", city.lon)),
                        .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
                        .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "2")]
        get(c.url!) { json in
            guard let d = json?["daily"] as? [String: Any],
                  let codes = d["weather_code"] as? [Int], let hi = d["temperature_2m_max"] as? [Double],
                  let lo = d["temperature_2m_min"] as? [Double], codes.count > day, hi.count > day, lo.count > day
            else { done(nil); return }
            let rain = (d["precipitation_probability_max"] as? [Any])?[safe: day] as? Int
            done(sentence(city: city.name, day: day, code: codes[day], lo: lo[day], hi: hi[day], rain: rain))
        }
    }

    static func sentence(city: String, day: Int, code: Int, lo: Double, hi: Double, rain: Int?) -> String {
        let (icon, words) = describe(code)
        var s = "\(icon) \(day == 0 ? "Hoy" : "Mañana") en \(city): \(words), \(Int(lo.rounded()))° a \(Int(hi.rounded()))°"
        if let r = rain, r >= 30 { s += ", \(r) % de lluvia" + (r >= 60 ? " ☂️" : "") }
        return s + "."
    }

    /// Códigos WMO que usa Open-Meteo
    static func describe(_ code: Int) -> (String, String) {
        switch code {
        case 0: return ("☀️", "despejado")
        case 1: return ("🌤️", "mayormente despejado")
        case 2: return ("⛅️", "parcialmente nublado")
        case 3: return ("☁️", "nublado")
        case 45, 48: return ("🌫️", "con neblina")
        case 51, 53, 55, 56, 57: return ("🌦️", "llovizna")
        case 61, 63, 66, 80, 81: return ("🌧️", "lluvia")
        case 65, 67, 82: return ("🌧️", "lluvia fuerte")
        case 71, 73, 75, 77, 85, 86: return ("🌨️", "nieve")
        case 95, 96, 99: return ("⛈️", "tormenta")
        default: return ("🌡️", "variable")
        }
    }

    private static func get(_ url: URL, _ done: @escaping ([String: Any]?) -> Void) {
        var req = URLRequest(url: url, timeout: 15)
        req.cachePolicy = .reloadIgnoringLocalCacheData          // nada en caché (regla: no se guarda lo que lee)
        let cfg = URLSessionConfiguration.ephemeral
        URLSession(configuration: cfg).dataTask(with: req) { data, _, _ in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { done(json) }
        }.resume()
    }
}

extension URLRequest {
    init(url: URL, timeout: TimeInterval) { self.init(url: url); timeoutInterval = timeout }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

// MARK: Cuándo lo dice

final class WeatherClock {
    unowned let pet: Pet
    private var timer: Timer?
    private var fetching = false

    init(pet: Pet) {
        self.pet = pet
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.check() }
    }

    static func dayKey(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }

    /// ¿Buen momento? No mientras escribes, presentas, duerme o estás lejos del Mac
    var goodMoment: Bool {
        let keyAge = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        return keyAge > 20 && Web.macIdle < 120 && !pet.presenting && !pet.sleepMode && !pet.menuOpen && !pet.dictation.listening
    }

    func check() {
        guard let city = Weather.city, !fetching else { return }
        let now = Date(), h = Calendar.current.component(.hour, from: now), today = WeatherClock.dayKey(now)
        let d = UserDefaults.standard
        var day: Int?, key = ""
        if h >= Weather.morningHour && h < 12 && d.string(forKey: "climaDichoManana") != today { day = 0; key = "climaDichoManana" }
        if h >= Weather.nightHour && d.string(forKey: "climaDichoNoche") != today { day = 1; key = "climaDichoNoche" }
        guard let which = day, goodMoment else { return }
        fetching = true
        Weather.forecast(city, day: which) { [weak self] text in
            guard let self = self else { return }
            self.fetching = false
            guard let t = text else { return }                         // sin red: lo intenta en la próxima vuelta
            d.set(today, forKey: key)
            self.tell(t)
        }
    }

    func showNow() {
        guard let city = Weather.city else { pet.say("¿Qué ciudad?", 2); return }
        let h = Calendar.current.component(.hour, from: Date())
        pet.say("…", 3)
        Weather.forecast(city, day: h >= 18 ? 1 : 0) { [weak self] t in self?.tell(t ?? "No pude ver el clima (¿sin internet?).") }
    }

    func tell(_ t: String) {
        if pet.chat.panel.isVisible { pet.chat.append("Clad", t, orange) }
        pet.say(t, 9); pet.hopV = 3
    }
}

extension Pet {
    /// Mi día → Clima → Ciudad…: la escribes, se busca y eliges entre las que encontró. thenShow: dice el clima al elegirla.
    func askCity(thenShow: Bool = false) {
        let alert = NSAlert()
        alert.messageText = "¿De qué ciudad te digo el clima?"
        alert.informativeText = "Se guarda solo la ciudad. Datos de Open-Meteo.com (gratis, sin cuenta)."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "Santiago"
        field.stringValue = Weather.city?.name ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "Buscar"); alert.addButton(withTitle: "Cancelar")
        if Weather.city != nil { alert.addButton(withTitle: "Quitar ciudad") }     // y con eso deja de avisar a las 8 y 21
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        let answer = alert.runModal()
        if answer == .alertThirdButtonReturn { Weather.city = nil; say("ok, sin clima", 1.5); return }
        guard answer == .alertFirstButtonReturn else { return }
        let q = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        say("🔎", 2)
        Weather.search(q) { [weak self] list in
            guard let self = self else { return }
            guard !list.isEmpty else { self.say("No encontré \"\(q)\"", 2.5); return }
            let pick = NSAlert()
            pick.messageText = "¿Cuál de estas?"
            for c in list.prefix(4) { pick.addButton(withTitle: c.name + (c.detail.isEmpty ? "" : " (" + c.detail + ")")) }
            pick.addButton(withTitle: "Cancelar")
            NSApp.activate(ignoringOtherApps: true)
            let r = pick.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            guard r >= 0 && r < min(4, list.count) else { return }
            Weather.city = list[r]
            if thenShow { self.weatherClock.showNow() } else { self.say("☀️ " + list[r].name, 2) }
        }
    }
}
