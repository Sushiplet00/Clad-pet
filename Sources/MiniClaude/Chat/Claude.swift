import Cocoa

// MARK: - Llamada suelta a Claude: sin conversación, sin herramientas y sin guardar la sesión.
// Para texto de terceros (lo que copiaste, una página): el resultado se muestra, nunca decide acciones.

enum Claude {
    enum Model: String { case haiku, sonnet }

    enum Failure: Error {
        case disabled, notInstalled, notReady(String), needsLogin(String), failed(String)
        var message: String {
            switch self {
            case .disabled: return "La IA está apagada (clic derecho → Ajustes → IA)."
            case .notInstalled: return "No encontré el comando `claude`. Instala Claude Code para usar la IA."
            case .notReady(let m): return m
            case .needsLogin(let m): return m + "\n\nAbre la Terminal y corre:  claude auth login"
            case .failed(let m): return m.isEmpty ? "Algo falló al llamar a Claude." : m
            }
        }
        var aiUnavailable: Bool { if case .failed = self { return false }; return true }
    }

    static func run(_ prompt: String, system: String, model: Model = .haiku,
                    done: @escaping (Result<String, Failure>) -> Void) {
        guard aiEnabled else { return done(.failure(.disabled)) }
        // Otra IA (modelo de Apple, Ollama, clave propia): misma llamada suelta, sin herramientas ni memoria
        if AI.provider != .claudeCode {
            guard AI.ready else { return done(.failure(.notReady("Falta configurar \(AI.provider.title) (clic derecho → Ajustes → IA)."))) }
            AI.ask(prompt, model: model.rawValue, system: system) { ok, text in
                done(ok && !text.isEmpty ? .success(text) : .failure(.failed(text)))
            }
            return
        }
        guard let claude = ChatWindow.claudePath() else { return done(.failure(.notInstalled)) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: claude)
        p.arguments = ["-p", "--model", AI.tier(model.rawValue), "--tools", "", "--strict-mcp-config",
                       "--setting-sources", "", "--no-session-persistence", "--system-prompt", system]
        p.currentDirectoryURL = supportDir
        let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
        p.standardInput = inPipe; p.standardOutput = outPipe; p.standardError = errPipe
        do { try p.run() } catch { return done(.failure(.failed("No pude abrir `claude`: \(error.localizedDescription)"))) }
        DispatchQueue.global().async {
            inPipe.fileHandleForWriting.write(prompt.data(using: .utf8)!)
            try? inPipe.fileHandleForWriting.close()
            let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            p.waitUntilExit()
            let text = out.trimmingCharacters(in: .whitespacesAndNewlines)
            let r: Result<String, Failure>
            if p.terminationStatus == 0 && !text.isEmpty { r = .success(text) }
            else {
                let msg = (err + "\n" + out).trimmingCharacters(in: .whitespacesAndNewlines)
                let low = msg.lowercased()
                r = .failure(low.contains("login") || low.contains("authenticate") || low.contains("auth") ? .needsLogin(msg) : .failed(msg))
            }
            DispatchQueue.main.async { done(r) }
        }
    }
}
