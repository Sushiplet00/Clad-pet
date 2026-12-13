import Cocoa
#if canImport(FoundationModels)
import FoundationModels             // modelo de Apple en el Mac (macOS 26 + Apple Intelligence). Con un SDK más viejo se compila sin él
#endif

// MARK: - Quién responde: Claude Code o una IA gratis en este Mac (el resto del código no sabe cuál)
//
// Solo opciones sin cobro extra: Claude Code va con la suscripción a Claude, y el modelo de Apple y Ollama son
// gratis y no sacan nada del Mac. Las claves de API (pago por uso) se dejaron fuera a propósito.

enum AIProvider: String, CaseIterable {
    case claudeCode = "claude"        // comando `claude`: tu suscripción, sin clave ni cobro por uso
    case apple = "apple"              // modelo de Apple Intelligence: gratis, sin clave, sin descargar, nada sale del Mac
    case ollama = "ollama"            // modelo local: gratis, nada sale del Mac

    var title: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .apple: return "Modelo de Apple (en este Mac)"
        case .ollama: return "Ollama (en este Mac)"
        }
    }
}

enum AI {
    static var provider: AIProvider {
        // Si nunca elegiste: la primera que funcione, en el orden del menú
        get {
            AIProvider(rawValue: UserDefaults.standard.string(forKey: "aiProvider") ?? "")
                ?? AIProvider.allCases.first(where: available) ?? .claudeCode
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "aiProvider") }
    }
    static var ollamaModel: String? {
        get { UserDefaults.standard.string(forKey: "ollamaModel") }
        set { UserDefaults.standard.set(newValue, forKey: "ollamaModel") }
    }

    static func available(_ p: AIProvider) -> Bool {
        switch p {
        case .claudeCode: return ChatWindow.claudePath() != nil
        case .apple: return AppleModel.status == nil
        case .ollama: return !(ollamaModel ?? "").isEmpty
        }
    }
    static var ready: Bool { available(provider) }
    static var isClaude: Bool { provider == .claudeCode }

    /// Nombre para mostrar de quién contestó
    static func who(_ requested: String = "haiku") -> String {
        switch provider {
        case .claudeCode: return ModelPrefs.model(requested) == "sonnet" ? "Claude (Sonnet)" : "Claude"
        case .apple: return "Modelo de Apple"
        case .ollama: return ollamaModel ?? "Ollama"
        }
    }

    /// A quién le llega el texto (para los avisos de privacidad)
    static var destination: String {
        switch provider {
        case .claudeCode: return "Anthropic"
        case .apple: return "el modelo de Apple, en este Mac (no sale de aquí)"
        case .ollama: return "Ollama, en este Mac (no sale de aquí)"
        }
    }

    /// Una pregunta suelta a la IA gratis elegida (sin memoria, sin herramientas). Responde en el hilo principal.
    /// Claude Code no pasa por aquí: va por el comando `claude` (ver Claude.run y ChatWindow.ask).
    static func ask(_ input: String, system: String, done: @escaping (Bool, String) -> Void) {
        switch provider {
        case .claudeCode:
            done(false, "Claude Code no va por aquí.")
        case .apple:
            AppleModel.ask(input, system: system, done: done)
        case .ollama:
            guard let model = ollamaModel else { done(false, "Falta elegir un modelo de Ollama en Ajustes → IA."); return }
            var req = URLRequest(url: URL(string: "http://localhost:11434/v1/chat/completions")!)
            req.httpMethod = "POST"
            req.timeoutInterval = 180                  // un modelo local puede tardar en cargar
            req.setValue("application/json", forHTTPHeaderField: "content-type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: [
                "model": model, "stream": false,
                "messages": [["role": "system", "content": system], ["role": "user", "content": input]]])
            URLSession.shared.dataTask(with: req) { data, resp, err in
                let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
                let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                var ok = false, text = ""
                if let err = err {
                    text = "No pude hablar con Ollama. ¿Está abierto? (\(err.localizedDescription))"
                } else if status == 200, let msg = (obj?["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any] {
                    text = msg["content"] as? String ?? ""; ok = true
                } else {
                    let detail = ((obj?["error"] as? [String: Any])?["message"] as? String) ?? (obj?["error"] as? String) ?? ""
                    text = "Ollama respondió con un error (\(status)). \(detail)"
                }
                DispatchQueue.main.async { done(ok, text.trimmingCharacters(in: .whitespacesAndNewlines)) }
            }.resume()
        }
    }

    /// Modelos instalados en Ollama (vacío si Ollama no está abierto)
    static func ollamaModels(done: @escaping ([String]) -> Void) {
        var req = URLRequest(url: URL(string: "http://localhost:11434/api/tags")!)
        req.timeoutInterval = 3
        URLSession.shared.dataTask(with: req) { data, _, _ in
            let o = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let names = (o?["models"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
            DispatchQueue.main.async { done(names) }
        }.resume()
    }

    /// ¿Hay una IA gratis lista para ofrecer si Claude Code deja de responder? (Apple primero, después Ollama)
    static var freeAlternative: AIProvider? { [AIProvider.apple, .ollama].first(where: available) }
}

// MARK: - Modelo de Apple (Foundation Models): gratis, en el Mac, sin clave

/// El modelo de Apple Intelligence que viene con macOS 26. Pide: Mac con chip M, macOS 26 o posterior,
/// Apple Intelligence activado (Ajustes del Sistema → Apple Intelligence y Siri) y un idioma que soporte.
/// Ventana de contexto chica (~4.000 tokens entre instrucciones, pedido y respuesta): los textos largos se recortan.
enum AppleModel {
    static let maxInput = 8_000           // caracteres (~2.500 tokens en español) para dejar sitio a instrucciones y respuesta

    /// nil = listo. Si no, por qué no se puede, en palabras para el usuario
    static var status: String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.deviceNotEligible): return "Este Mac no es compatible con Apple Intelligence (necesita chip M)."
            case .unavailable(.appleIntelligenceNotEnabled):
                return "Activa Apple Intelligence en Ajustes del Sistema → Apple Intelligence y Siri."
            case .unavailable(.modelNotReady): return "El modelo de Apple se está descargando o preparando. Prueba en un rato."
            case .unavailable: return "El modelo de Apple no está disponible (revisa el idioma del sistema y Apple Intelligence)."
            }
        }
        return "Necesita macOS 26 o posterior."
        #else
        return "Esta copia se compiló sin el modelo de Apple (hace falta Xcode 26 / macOS 26 SDK)."
        #endif
    }

    /// El error en palabras para el usuario. En macOS 27 los errores del modelo pasaron a `LanguageModelError`
    /// (el `GenerationError` de macOS 26 quedó obsoleto); en macOS 26 se muestra el mensaje de Apple tal cual.
    /// `LanguageModelError` solo existe en el SDK de macOS 27 (Swift 6.4): con herramientas de macOS 26 se salta.
    static func explain(_ error: Error) -> String {
        #if canImport(FoundationModels) && compiler(>=6.4)
        if #available(macOS 27.0, *), let e = error as? LanguageModelError {
            switch e {
            case .contextSizeExceeded: return "Es demasiado texto para el modelo de Apple. Prueba con algo más corto."
            case .guardrailViolation, .refusal: return "El modelo de Apple no quiso responder eso (sus filtros de seguridad son estrictos)."
            case .unsupportedLanguageOrLocale: return "El modelo de Apple no soporta ese idioma."
            case .rateLimited: return "El modelo de Apple está ocupado. Prueba en un rato."
            case .timeout: return "El modelo de Apple tardó demasiado. Prueba de nuevo."
            default: break
            }
        }
        #endif
        return "El modelo de Apple falló: \(error.localizedDescription)"
    }

    static func ask(_ input: String, system: String, done: @escaping (Bool, String) -> Void) {
        if let why = status { done(false, why); return }
        let cut = input.count > maxInput ? String(input.prefix(maxInput)) + "\n(texto recortado)" : input
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            Task {
                var ok = false, out = ""
                do {
                    let session = LanguageModelSession(instructions: system)
                    out = try await session.respond(to: cut).content
                    ok = true
                } catch {
                    out = AppleModel.explain(error)
                }
                let (fOk, fOut) = (ok, out.trimmingCharacters(in: .whitespacesAndNewlines))
                await MainActor.run { done(fOk, fOut) }
            }
            return
        }
        #endif
        done(false, "El modelo de Apple no está disponible.")
    }
}
