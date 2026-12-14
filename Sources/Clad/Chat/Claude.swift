import Cocoa

// MARK: - Llamada suelta a Claude: sin conversación, sin herramientas y sin guardar la sesión.
// Para texto de terceros (lo que copiaste, una página): el resultado se muestra, nunca decide acciones.

enum Claude {
    enum Model: String { case haiku, sonnet }

    enum Failure: Error {
        case disabled, notInstalled, notReady(String), needsLogin(String), failed(String), offline, timedOut(Int), cancelled
        var message: String {
            switch self {
            case .disabled: return "La IA está apagada (clic derecho → Clad → Ajustes → IA)."
            case .notInstalled: return "No encontré el comando `claude`. Instala Claude Code, o elige una IA gratis que corre en este Mac (clic derecho → Clad → Ajustes → IA)."
            case .notReady(let m): return m
            case .needsLogin(let m): return m + "\n\nAbre la Terminal y corre:  claude auth login"
            case .failed(let m): return m.isEmpty ? "Algo falló al llamar a Claude." : m
            case .offline: return "No hay internet, así que no puedo llamar a Claude."
            case .timedOut(let s): return "Claude no respondió en \(s) segundos y lo corté. Puede ser la red o que Claude Code esté esperando algo (por ejemplo, que inicies sesión). Prueba de nuevo."
            case .cancelled: return "Lo cancelé."
            }
        }
        /// true: la IA no está disponible y la acción puede seguir con su versión sin IA. Cancelar no cuenta: lo pediste tú.
        var aiUnavailable: Bool {
            switch self {
            case .failed, .cancelled: return false
            default: return true
            }
        }
    }

    /// Cuánto se espera a `claude` antes de cortarlo. Sonnet piensa más, así que tiene más margen.
    static func timeout(for model: String) -> Int { model == "sonnet" ? 240 : 120 }

    // MARK: Lo que está corriendo (para cancelarlo con Esc)

    /// Una llamada a `claude` en curso
    final class Job {
        let process: Process
        var cancelled = false, timedOut = false
        init(_ p: Process) { process = p }
    }
    // Algunas acciones (música) llaman desde otro hilo: la lista va con candado
    private static var running: [Job] = []
    private static let lock = NSLock()
    private static func track(_ j: Job) { lock.lock(); running.append(j); lock.unlock() }
    private static func untrack(_ j: Job) { lock.lock(); running.removeAll { $0 === j }; lock.unlock() }

    /// Corta todo lo que esté corriendo. true si había algo.
    @discardableResult
    static func cancelAll() -> Bool {
        lock.lock(); let jobs = running; lock.unlock()
        for j in jobs where j.process.isRunning { j.cancelled = true; j.process.terminate() }
        return !jobs.isEmpty
    }
    static var busy: Bool { lock.lock(); defer { lock.unlock() }; return !running.isEmpty }

    /// Corre `claude` con los argumentos dados, le pasa `input` y devuelve la salida en el hilo principal.
    /// Con tope de espera, cancelable con `cancelAll()`, y leyendo la salida y los errores a la vez
    /// (si se leían uno después del otro, un error largo podía dejar todo trabado).
    static func launch(_ claude: String, _ args: [String], input: String, timeout: Int,
                       done: @escaping (Result<String, Failure>) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: claude)
        p.arguments = args
        p.currentDirectoryURL = supportDir
        p.environment = Privacy.claudeEnvironment
        let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
        p.standardInput = inPipe; p.standardOutput = outPipe; p.standardError = errPipe
        do { try p.run() } catch { return done(.failure(.failed("No pude abrir `claude`: \(error.localizedDescription)"))) }
        let job = Job(p)
        track(job)
        let killer = DispatchWorkItem { if p.isRunning { job.timedOut = true; p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(timeout), execute: killer)

        DispatchQueue.global().async {
            let group = DispatchGroup()
            var errData = Data()
            group.enter()
            DispatchQueue.global().async { errData = errPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
            inPipe.fileHandleForWriting.write(input.data(using: .utf8)!)
            try? inPipe.fileHandleForWriting.close()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.wait()
            p.waitUntilExit()
            killer.cancel()
            let out = String(data: outData, encoding: .utf8) ?? ""
            let err = String(data: errData, encoding: .utf8) ?? ""
            let text = out.trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async {
                untrack(job)
                let r: Result<String, Failure>
                if job.cancelled { r = .failure(.cancelled) }
                else if job.timedOut { r = .failure(.timedOut(timeout)) }
                else if p.terminationStatus == 0 && !text.isEmpty { r = .success(text) }
                else {
                    let msg = (err + "\n" + out).trimmingCharacters(in: .whitespacesAndNewlines)
                    let low = msg.lowercased()
                    if NetWatch.offline { r = .failure(.offline) }
                    else { r = .failure(low.contains("login") || low.contains("authenticate") || low.contains("auth") ? .needsLogin(msg) : .failed(msg)) }
                }
                done(r)
            }
        }
    }

    static func run(_ prompt: String, system: String, model: Model = .haiku,
                    done: @escaping (Result<String, Failure>) -> Void) {
        guard aiEnabled else { return done(.failure(.disabled)) }
        // IA gratis en el Mac (modelo de Apple u Ollama): la misma llamada suelta, sin herramientas ni memoria
        if !AI.isClaude {
            guard AI.ready else { return done(.failure(.notReady("Falta configurar \(AI.provider.title) (clic derecho → Clad → Ajustes → IA)."))) }
            AI.ask(prompt, system: system) { ok, text in done(ok && !text.isEmpty ? .success(text) : .failure(.failed(text))) }
            return
        }
        guard let claude = ChatWindow.claudePath() else { return done(.failure(.notInstalled)) }
        // Sin red no tiene sentido esperar: la acción sigue al tiro con su versión sin IA
        if NetWatch.offline { return done(.failure(.offline)) }
        let m = ModelPrefs.model(model.rawValue)
        launch(claude, ["-p", "--model", m, "--effort", ModelPrefs.effort, "--tools", "", "--strict-mcp-config",
                        "--setting-sources", "", "--no-session-persistence", "--system-prompt", system],
               input: prompt, timeout: timeout(for: m), done: done)
    }
}
