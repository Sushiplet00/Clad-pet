import Cocoa

// MARK: - Elegir quién responde (Ajustes → IA) y "Sobre ti"

extension Pet {
    func toggleAI() { chooseAI(aiEnabled ? nil : AI.provider) }

    /// Elegir quién responde. nil = sin IA. Si falta configurar algo, lo pide primero; si cancelas, no cambia nada.
    func chooseAI(_ choice: AIProvider?) {
        guard let c = choice else {
            aiEnabled = false; afterAIChange(); return
        }
        func use() { AI.provider = c; aiEnabled = true; afterAIChange() }
        switch c {
        case .claudeCode, .apple:
            use()
        case .ollama:
            AI.ollamaModels { names in
                guard !names.isEmpty else {
                    self.aiAlert("No encuentro Ollama",
                        "Ollama corre modelos de IA en tu Mac, gratis y sin internet. No hay que iniciar sesión.\n\n"
                        + "1. Descárgalo de ollama.com y ábrelo.\n2. En la Terminal: ollama pull llama3.2\n3. Vuelve a elegir esta opción.\n\n"
                        + "Ojo: un modelo local entiende peor los pedidos que Claude, y en un Mac con poca memoria va lento.")
                    return
                }
                guard let m = self.pick("¿Qué modelo de Ollama uso?", names, current: AI.ollamaModel) else { return }
                AI.ollamaModel = m; use()
            }
        case .anthropicKey:
            guard let key = askKey("Tu clave de la API de Anthropic",
                    "No es un inicio de sesión: es una clave que sacas de console.anthropic.com → API Keys. "
                    + "Se cobra por uso, a la cuenta dueña de la clave, aparte de cualquier suscripción a Claude. "
                    + "Se guarda solo en el Llavero de este Mac.", account: c.keyAccount) else { return }
            if !key.isEmpty { Keychain.set(key, c.keyAccount) }
            use()
        case .compatible:
            guard let base = askText("Dirección de la API",
                    "Ej.: https://api.openai.com/v1 · https://generativelanguage.googleapis.com/v1beta/openai · https://api.groq.com/openai/v1 · http://localhost:1234/v1 (LM Studio)",
                    AI.compatBase ?? "https://api.openai.com/v1"),
                  URL(string: base)?.scheme?.hasPrefix("http") == true else { return }
            guard let model = askText("¿Qué modelo?", "El nombre exacto que da ese servicio, por ejemplo gpt-4o-mini o gemini-2.5-flash.",
                                      AI.compatModel ?? "") , !model.isEmpty else { return }
            let isLocal = ["localhost", "127.0.0.1"].contains(URL(string: base)?.host ?? "")
            if !isLocal {
                guard let key = askKey("La clave de esa IA",
                        "No hay botón de iniciar sesión con ChatGPT o Gemini para apps como esta: se usa una clave de API que sacas de tu cuenta "
                        + "en ese servicio. Se cobra por uso a esa cuenta, aparte de ChatGPT Plus o Gemini Advanced. Se guarda solo en el Llavero.",
                        account: c.keyAccount) else { return }
                if !key.isEmpty { Keychain.set(key, c.keyAccount) }
            }
            AI.compatBase = base; AI.compatModel = model; use()
        }
    }

    func afterAIChange() {
        chat.updateTitle()
        let on = chat.aiOn
        say(on ? "🧠 " + AI.who("haiku") : "⚙️ sin IA", 1.5)
        guard on else {
            report("Modo sin IA: no uso internet ni ninguna IA. Entiendo pedidos concretos (escribe \"ayuda\" para verlos)."); return
        }
        var msg = "Ahora responde \(AI.provider.title). Lo que me preguntes va a \(AI.destination)."
        if AI.provider != .claudeCode { msg += " El chat no recuerda la conversación: cada pregunta va suelta." }
        if !AI.hasTiers { msg += " Con un solo modelo no hay \"pasar a Sonnet\" en lo difícil." }
        report(msg)
    }

    func aiAlert(_ title: String, _ text: String) {
        let a = NSAlert(); a.messageText = title; a.informativeText = text
        NSApp.activate(ignoringOtherApps: true); a.runModal()
    }

    func pick(_ title: String, _ options: [String], current: String?) -> String? {
        if options.count == 1 { return options[0] }
        let a = NSAlert(); a.messageText = title
        let pop = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        pop.addItems(withTitles: options)
        if let c = current, options.contains(c) { pop.selectItem(withTitle: c) }
        a.accessoryView = pop
        a.addButton(withTitle: "Usar"); a.addButton(withTitle: "Cancelar")
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal() == .alertFirstButtonReturn ? pop.titleOfSelectedItem : nil
    }

    func askText(_ title: String, _ text: String, _ value: String) -> String? {
        let a = NSAlert(); a.messageText = title; a.informativeText = text
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24)); f.stringValue = value
        a.accessoryView = f
        a.addButton(withTitle: "Seguir"); a.addButton(withTitle: "Cancelar")
        NSApp.activate(ignoringOtherApps: true)
        a.window.initialFirstResponder = f
        guard a.runModal() == .alertFirstButtonReturn else { return nil }
        return f.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Campo con puntos. keep = ya hay una clave guardada: vacío la conserva, y aparece "Borrar clave".
    /// Devuelve nil si cancelas; "" si conservas la que había.
    func askKey(_ title: String, _ text: String, account: String) -> String? {
        let keep = Keychain.has(account)
        let a = NSAlert(); a.messageText = title
        a.informativeText = text + (keep ? "\n\nYa hay una guardada: deja el campo vacío para seguir usándola." : "")
        let f = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        f.placeholderString = keep ? "•••• (guardada)" : "Pega la clave"
        a.accessoryView = f
        a.addButton(withTitle: "Guardar"); a.addButton(withTitle: "Cancelar")
        if keep { a.addButton(withTitle: "Borrar clave") }
        NSApp.activate(ignoringOtherApps: true)
        a.window.initialFirstResponder = f
        let r = a.runModal()
        if r == .alertThirdButtonReturn {
            Keychain.delete(account)
            say("🧽 clave borrada", 1.5)
            return nil
        }
        guard r == .alertFirstButtonReturn else { return nil }
        let k = f.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if k.isEmpty && !keep { NSSound.beep(); return nil }
        return k
    }

    func openProfile() { ProfileWindow.shared.show(pet: self, firstRun: false) }
}
