import Cocoa
import Security                     // Llavero: claves de API de otras IA (ver Keychain)
#if canImport(FoundationModels)
import FoundationModels             // modelo de Apple en el Mac (macOS 26 + Apple Intelligence). Con un SDK más viejo se compila sin él
#endif

// MARK: - Quién responde: Claude Code, Ollama en este Mac o una clave propia (el resto del código no sabe cuál)

/// Llavero de macOS: el único lugar donde se guarda una clave. Nunca en un archivo ni junto al ejecutable.
/// Ojo: con la app sin firma (o firmada ad-hoc), cada compilación nueva hace que macOS pregunte otra vez
/// si MiniClaude puede leer la clave. Con firma estable (Developer ID) pregunta una sola vez.
enum Keychain {
    static let service = "MiniClaude"
    static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func get(_ account: String) -> String? {
        var q = base(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func has(_ account: String) -> Bool { get(account)?.isEmpty == false }
    @discardableResult
    static func set(_ value: String, _ account: String) -> Bool {
        delete(account)
        var q = base(account)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly   // no viaja a iCloud ni a otro Mac
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static func delete(_ account: String) { SecItemDelete(base(account) as CFDictionary) }
}

/// Proveedores. Para agregar otro: un case aquí, su `available`, y su rama en `AI.ask`.
/// No hay más proveedores con clave a propósito: cada uno cobra por uso a quien pone la clave,
/// y tener ChatGPT Plus o Gemini Advanced NO da una clave de API (se paga aparte).
/// "Compatible con OpenAI" ya cubre OpenAI, Gemini, Groq, OpenRouter y LM Studio con la misma llamada.
enum AIProvider: String, CaseIterable {
    case claudeCode = "claude"        // comando `claude`: usa tu suscripción, sin clave ni cobro por uso
    case apple = "apple"              // modelo de Apple Intelligence en el Mac: gratis, sin clave, sin descargar, nada sale
    case ollama = "ollama"            // modelo local: gratis, nada sale de tu Mac
    case anthropicKey = "anthropic"   // tu clave de la API de Anthropic: pagas por uso
    case compatible = "compatible"    // otra IA con API estilo OpenAI (dirección + modelo + clave)

    var title: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .apple: return "Modelo de Apple (en este Mac)"
        case .ollama: return "Ollama (en este Mac)"
        case .anthropicKey: return "Mi clave de Anthropic"
        case .compatible: return "Otra IA (compatible con OpenAI)"
        }
    }
    var keyAccount: String { rawValue }
}

enum ModelMode: String { case auto, haiku, sonnet }

enum AI {
    static var provider: AIProvider {
        // Si nunca elegiste: la primera que funcione, en este orden (el mismo del menú)
        get {
            AIProvider(rawValue: UserDefaults.standard.string(forKey: "aiProvider") ?? "")
                ?? AIProvider.allCases.first(where: available) ?? .claudeCode
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "aiProvider") }
    }
    /// Solo para Claude (Code o clave): Automático = Haiku y Sonnet cuando el pedido es difícil
    static var modelMode: ModelMode {
        get { ModelMode(rawValue: UserDefaults.standard.string(forKey: "aiModelMode") ?? "") ?? .auto }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "aiModelMode") }
    }
    static var ollamaModel: String? {
        get { UserDefaults.standard.string(forKey: "ollamaModel") }
        set { UserDefaults.standard.set(newValue, forKey: "ollamaModel") }
    }
    static var compatBase: String? {
        get { UserDefaults.standard.string(forKey: "compatBase") }
        set { UserDefaults.standard.set(newValue, forKey: "compatBase") }
    }
    static var compatModel: String? {
        get { UserDefaults.standard.string(forKey: "compatModel") }
        set { UserDefaults.standard.set(newValue, forKey: "compatModel") }
    }

    static func available(_ p: AIProvider) -> Bool {
        switch p {
        case .claudeCode: return ChatWindow.claudePath() != nil
        case .apple: return AppleModel.status == nil
        case .ollama: return !(ollamaModel ?? "").isEmpty
        case .anthropicKey: return Keychain.has(p.keyAccount)
        case .compatible: return !(compatBase ?? "").isEmpty && !(compatModel ?? "").isEmpty
        }
    }
    static var ready: Bool { available(provider) }

    /// ¿Hay dos modelos (rápido y capaz)? Solo con Claude. Con Ollama u otra IA hay uno solo, así que no se "escala"
    static var hasTiers: Bool { provider == .claudeCode || provider == .anthropicKey }

    /// "haiku" o "sonnet" según lo que pidió quien llama y el selector de modelo
    static func tier(_ requested: String) -> String {
        switch modelMode { case .auto: return requested; case .haiku: return "haiku"; case .sonnet: return "sonnet" }
    }

    /// Nombre para mostrar de quién contestó
    static func who(_ requested: String) -> String {
        switch provider {
        case .claudeCode, .anthropicKey: return tier(requested) == "sonnet" ? "Claude (Sonnet)" : "Claude"
        case .apple: return "Modelo de Apple"
        case .ollama: return ollamaModel ?? "Ollama"
        case .compatible: return compatModel ?? "IA"
        }
    }

    /// A quién le llega el texto (para los avisos de privacidad)
    static var destination: String {
        switch provider {
        case .claudeCode, .anthropicKey: return "Anthropic"
        case .apple: return "el modelo de Apple, en este Mac (no sale de aquí)"
        case .ollama: return "Ollama, en este Mac (no sale de aquí)"
        case .compatible: return URL(string: compatBase ?? "")?.host ?? "la IA que configuraste"
        }
    }

    static let anthropicModels = ["haiku": "claude-haiku-5-5", "sonnet": "claude-sonnet-5-5"]

    /// Una pregunta suelta por HTTP (sin memoria, sin herramientas). Responde en el hilo principal.
    static func ask(_ input: String, model requested: String, system: String,
                    done: @escaping (Bool, String) -> Void) {
        var req: URLRequest
        var body: [String: Any]
        switch provider {
        case .claudeCode:
            done(false, "Claude Code no va por aquí."); return
        case .apple:
            AppleModel.ask(input, system: system, done: done); return
        case .anthropicKey:
            guard let key = Keychain.get(AIProvider.anthropicKey.keyAccount) else { done(false, "No encontré tu clave en el Llavero."); return }
            req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
            req.setValue(key, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            body = ["model": anthropicModels[tier(requested)] ?? anthropicModels["haiku"]!, "max_tokens": 1500,
                    "system": system, "messages": [["role": "user", "content": input]]]
        case .ollama, .compatible:
            let local = provider == .ollama
            let baseURL = local ? "http://localhost:11434/v1" : (compatBase ?? "")
            guard let url = URL(string: baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) + "/chat/completions"),
                  let model = local ? ollamaModel : compatModel else { done(false, "Falta configurar la IA en Ajustes."); return }
            req = URLRequest(url: url)
            if !local, let key = Keychain.get(AIProvider.compatible.keyAccount), !key.isEmpty {
                req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            }
            body = ["model": model, "stream": false,
                    "messages": [["role": "system", "content": system], ["role": "user", "content": input]]]
        }
        req.httpMethod = "POST"
        req.timeoutInterval = provider == .ollama ? 180 : 60          // un modelo local puede tardar en cargar
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let isOllama = provider == .ollama
        URLSession.shared.dataTask(with: req) { data, resp, err in
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            var ok = false, text = ""
            if let err = err {
                text = isOllama ? "No pude hablar con Ollama. ¿Está abierto? (\(err.localizedDescription))" : err.localizedDescription
            } else if status == 200, let o = obj {
                if let blocks = o["content"] as? [[String: Any]] {                                   // Anthropic
                    text = blocks.compactMap { $0["text"] as? String }.joined(separator: "\n"); ok = true
                } else if let msg = (o["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any] {   // estilo OpenAI
                    text = msg["content"] as? String ?? ""; ok = true
                }
            }
            if !ok && text.isEmpty {
                let detail = ((obj?["error"] as? [String: Any])?["message"] as? String) ?? (obj?["error"] as? String) ?? ""
                text = status == 401 || status == 403 ? "La clave no funcionó (\(status)). Cámbiala en Ajustes → IA."
                     : status == 429 ? "La IA dice que hay demasiados pedidos o se acabó el saldo (429). \(detail)"
                     : "La IA respondió con un error (\(status)). \(detail)"
            }
            DispatchQueue.main.async { done(ok, text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }.resume()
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
    static func explain(_ error: Error) -> String {
        #if canImport(FoundationModels)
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
