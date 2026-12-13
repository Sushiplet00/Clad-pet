import Cocoa
import ServiceManagement

// MARK: - Las secciones de configuración de la ventana de Ajustes (SettingsWindow, en Support/Privacy.swift)
//
// Regla del proyecto (2026-12-12): radial para acciones de uno o dos clics, ventana para configurar. Todo lo que antes
// eran interruptores y opciones del radial (IA, modelo, apariencia, tamaño de la SD, app de música, abrir al iniciar
// sesión, travesuras, ciudad del clima) vive aquí. Cada control guarda al tiro (como los Ajustes del Sistema): no hay
// botón Guardar.

/// Destino de un control (NSControl no retiene su target): la ventana guarda estos mientras la página está a la vista
final class SettingsAction: NSObject {
    let handler: (NSControl) -> Void
    init(_ h: @escaping (NSControl) -> Void) { handler = h }
    // La página se vuelve a armar dentro del handler (y suelta este objeto): que siga vivo hasta terminar
    @objc func fire(_ sender: NSControl) { withExtendedLifetime(self) { handler(sender) } }
}

/// Clad en vivo: copia lo que está dibujando ahora mismo (su color, su tamaño y lo que está haciendo) y lo muestra
/// más grande, con los pixeles nítidos. Usa el mismo dibujo que el de la pantalla, así que nunca se desfasa.
final class LivePetView: NSView {
    weak var pet: Pet?
    let zoom: CGFloat = 1.6
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 200) }

    override func draw(_ dirty: NSRect) {
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
        guard let pet, let rep = pet.bitmapImageRepForCachingDisplay(in: pet.bounds) else { return }
        pet.cacheDisplay(in: pet.bounds, to: rep)
        let w = pet.bounds.width * zoom, h = pet.bounds.height * zoom
        let rect = NSRect(x: ((bounds.width - w) / 2).rounded(), y: 6, width: w.rounded(), height: h.rounded())
        NSGraphicsContext.current?.imageInterpolation = .none
        rep.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false,
                 hints: [.interpolation: NSNumber(value: NSImageInterpolation.none.rawValue)])
    }
}

extension SettingsWindow {
    // MARK: Piezas de control

    func act(_ h: @escaping (NSControl) -> Void) -> SettingsAction {
        let a = SettingsAction(h); boxes.append(a); return a
    }

    func checkbox(_ title: String, on: Bool, enabled: Bool = true, _ h: @escaping (Bool) -> Void) -> NSButton {
        let b = SettingsButton(checkboxWithTitle: title, target: nil, action: nil).on { b in h(b.state == .on) }
        b.state = on ? .on : .off
        b.isEnabled = enabled
        return b
    }

    func radio(_ title: String, on: Bool, enabled: Bool = true, _ h: @escaping () -> Void) -> NSButton {
        let b = SettingsButton(radioButtonWithTitle: title, target: nil, action: nil).on { _ in h() }
        b.state = on ? .on : .off
        b.isEnabled = enabled
        return b
    }

    /// Botonera de opciones (como Chico · Normal · Grande). disabled: índices que no se pueden elegir.
    func segmented(_ labels: [String], selected: Int?, disabled: Set<Int> = [], _ h: @escaping (Int) -> Void) -> NSSegmentedControl {
        let a = act { c in h((c as! NSSegmentedControl).selectedSegment) }
        let s = NSSegmentedControl(labels: labels, trackingMode: .selectOne, target: a, action: #selector(SettingsAction.fire(_:)))
        if let i = selected { s.selectedSegment = i }
        for i in disabled { s.setEnabled(false, forSegment: i) }
        return s
    }

    /// Una opción con su explicación debajo, corrida a la altura del texto del botón
    func option(_ control: NSView, _ note: String) -> NSView {
        let n = para(note, small: true)
        let indent = NSStackView(views: [n]); indent.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        let s = NSStackView(views: [control, indent]); s.orientation = .vertical; s.alignment = .leading; s.spacing = 1
        return s
    }

    /// Un cuadrado de color para los botones de Color
    func swatch(_ c: NSColor, eyes: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 18, height: 14), flipped: false) { r in
            c.setFill(); NSBezierPath(roundedRect: r, xRadius: 3, yRadius: 3).fill()
            eyes.setFill(); NSRect(x: 5, y: 6, width: 2, height: 4).fill(); NSRect(x: 11, y: 6, width: 2, height: 4).fill()
            return true
        }
    }

    // MARK: General

    func generalPage() -> [NSView] {
        var v: [NSView] = [title("General")]
        guard let p = pet else { return v }

        v.append(heading("Al encender el Mac"))
        let isApp = Bundle.main.bundleURL.pathExtension == "app"
        let login = SMAppService.mainApp.status == .enabled
        v.append(option(checkbox("Abrir Clad al iniciar sesión", on: login, enabled: isApp) { [weak self] _ in
            p.toggleLoginItem(); self?.render()
        }, isApp ? "Se puede cambiar también en Ajustes del Sistema → General → Ítems de inicio." : "Solo funciona con la app instalada."))

        v.append(heading("Travesuras"))
        v.append(option(checkbox("Hacer travesuras", on: Pranks.enabled) { on in
            Pranks.enabled = on
            p.say(on ? "😈" : "😇", 1.2)
            // al encenderlas hace una de muestra, para que veas qué es
            if on { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { p.prankClock.go() } }
        }, "Trote y paracaídas, \(Pranks.perDay) al día entre las 8 y las 22 h, solo cuando no estás ocupado. Al encenderlas hace una de muestra."))

        v.append(heading("Clima"))
        if let city = Weather.city {
            v.append(para("Te aviso el clima de \(city.name) a las \(Weather.morningHour) y a las \(Weather.nightHour) h. "
                + "Se guarda solo la ciudad; los datos son de Open-Meteo.com."))
            v.append(row([button("Cambiar ciudad…") { [weak self] in p.askCity(); self?.renderSoon() },
                          button("Quitar ciudad") { [weak self] in Weather.city = nil; p.say("ok, sin clima", 1.5); self?.render() }]))
        } else {
            v.append(para("Sin ciudad: no te aviso el clima. Si eliges una, te lo digo a las \(Weather.morningHour) y a las \(Weather.nightHour) h. "
                + "Se guarda solo la ciudad; los datos son de Open-Meteo.com."))
            v.append(row([button("Elegir ciudad…") { [weak self] in p.askCity(); self?.renderSoon() }]))
        }

        v.append(heading("Música"))
        let players: [Music.Player] = [.spotify, .music]
        let notInstalled = Set(players.indices.filter { !players[$0].installed })
        v.append(row([NSTextField(labelWithString: "App por defecto:"),
                      segmented(players.map { $0.label }, selected: players.firstIndex(of: Music.preferred), disabled: notInstalled) { i in
            p.musicAppFromMenu(players[i])
        }]))
        v.append(para("La uso cuando no está sonando ninguna.", small: true))

        // Radio (Música → Radio): música que no eliges tú, con la perilla entre lo tuyo y lo distinto
        v.append(heading("Radio"))
        let mixes = MusicRadio.Mix.allCases
        v.append(row([NSTextField(labelWithString: "Qué pone:"),
                      segmented(mixes.map { $0.label }, selected: mixes.firstIndex(of: MusicRadio.mix)) { [weak self] i in
            MusicRadio.mix = mixes[i]
            p.say("📻 " + mixes[i].label.lowercased(), 1.5)
            self?.render()
        }]))
        v.append(para("Parecido a lo mío: las fuentes que marcaste como tuyas. Sorpréndeme: las distintas. Mezcla: una u otra cada vez "
            + "que la prendes. «Otra cosa» en el menú siempre salta a algo distinto. Con IA y con tus gustos escritos, elige leyendo tus gustos.",
            small: true))
        let spotify = MusicRadio.usesSpotify
        let srcs = MusicRadio.sources(spotify: spotify)
        v.append(para(spotify
            ? "Suena en Spotify (tu app por defecto). Spotify no deja que otra app busque ni recomiende, así que pone solo lo que agregues aquí: "
              + "tu Descubrimiento semanal o un Daily Mix como tuyos, y playlists de otros géneros como distintas."
            : "Suena en Música, sin abrirte la ventana, con tu cuenta de Apple Music. Las radios en vivo de Apple no salen de tu biblioteca.",
            small: true))
        if !spotify {
            v.append(para("¿Tienes una estación personal en Apple Music (la que se llama «Estación de» y tu nombre, y aprende de lo que escuchas)? "
                + "Ábrela en Música, toca ⋯ → Compartir → Copiar enlace y agrégala abajo como tuya. Así la radio la usa cuando pides algo parecido a lo tuyo.",
                small: true))
        }
        if srcs.isEmpty { v.append(para("Todavía no hay nada que poner: agrega un enlace.", small: true)) }
        for src in srcs {
            let custom = MusicRadio.added.contains(src)
            let buttons: [NSView] = custom ? [button("Quitar") { [weak self] in MusicRadio.remove(src); self?.render() }] : []
            v.append(fileRow(src.name, src.mine ? "Parecido a lo tuyo" : "Distinta, para sorprenderte", buttons: buttons))
        }
        func addCopied(mine: Bool) {
            let s = NSPasteboard.general.string(forType: .string) ?? ""
            guard var src = MusicRadio.parseLink(s) else {
                p.say("copia un enlace de Apple Music o Spotify", 3); return
            }
            src.mine = mine
            p.say(MusicRadio.add(src) ? "📻 agregada" : "ya estaba", 1.5)
        }
        v.append(row([button("Agregar el enlace copiado como mío") { [weak self] in addCopied(mine: true); self?.render() },
                      button("…como distinto") { [weak self] in addCopied(mine: false); self?.render() }]))
        v.append(para("En Música o Spotify: Compartir → Copiar enlace (estación, playlist, álbum o artista) y toca un botón.", small: true))

        v.append(heading("Tus gustos musicales"))
        let liked = Music.likes.count
        let taste = MusicTaste.text
        v.append(para(taste.isEmpty
            ? "Todavía no escribes tus gustos. Se arman con tus «Me gusta» cuando tocas Actualizar, y puedes escribirlos a mano."
            : taste.components(separatedBy: "\n").filter { !$0.hasPrefix("#") && !$0.isEmpty }.prefix(8).joined(separator: "\n")))
        v.append(row([button("Actualizar con mis me gusta (\(liked))") { [weak self] in
                          MusicTaste.update { m in DispatchQueue.main.async { p.say(String(m.prefix(50)), 3); self?.render() } }
                      },
                      button("Editar…") { MusicTaste.edit() },
                      button("Borrar") { [weak self] in
                          self?.confirm("¿Borrar tus gustos musicales?", "La radio vuelve a elegir al azar dentro de lo tuyo o lo distinto. "
                              + "Tus me gusta no se borran (eso está en Privacidad).", "Borrar") { MusicTaste.erase(); self?.render() }
                      }]))
        v.append(para("Es texto que decides tú: Clad no anota lo que suena, solo lo que marcas con Me gusta y lo que escribas. "
            + "Con Claude Code, para elegir la radio le manda tus gustos y los nombres de las fuentes. Se ve y se borra también en Privacidad.",
            small: true))

        v.append(heading("En el menú"))
        v.append(para("«No molestar» está en el menú, en la burbuja Clad, porque se prende y se apaga en el momento. "
            + "Dormir está en el ícono de la barra de arriba.", small: true))
        return v
    }

    /// Para lo que se guarda después de un diálogo que termina solo (por ejemplo, elegir la ciudad tras buscarla)
    func renderSoon() {
        for t in [0.6, 3.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, self.panel.isVisible, self.current == .general, self.panel.attachedSheet == nil else { return }
                self.render()
            }
        }
    }

    // MARK: Apariencia

    func appearancePage() -> [NSView] {
        var v: [NSView] = [title("Apariencia")]
        guard let p = pet else { return v }
        func changed(_ emoji: String) {
            p.needsDisplay = true
            p.onSleepChange?(p.sleepMode)          // la pill de la barra de arriba también toma el color
            p.say(emoji, 1)
        }

        let live = LivePetView()
        live.pet = p
        preview = live
        v.append(live)
        v.append(para("Así se ve ahora mismo, haciendo lo que está haciendo. Los cambios se ven al tiro.", small: true))
        // 8 cuadros por segundo bastan para ver caminar y parpadear; solo mientras esta página está a la vista
        previewTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 8, repeats: true) { [weak self] _ in
            guard let self, self.panel.isVisible, self.panel.occlusionState.contains(.visible) else { return }
            self.preview?.needsDisplay = true
        }

        // Personaje: el de siempre y los de la carpeta personajes/ (se vuelve a mirar cada vez que se arma la página)
        PetCharacter.reload()
        let me = PetCharacter.current
        v.append(heading("Personaje"))
        let pick: [NSView] = PetCharacter.all.map { c in
            let b = SettingsButton(title: c.name, target: nil, action: nil).on { [weak self] _ in
                PetCharacter.currentID = c.id; changed("✨"); self?.render()
            }
            b.bezelStyle = .recessed; b.setButtonType(.pushOnPushOff); b.controlSize = .small
            b.state = me.id == c.id ? .on : .off
            return b
        }
        var at = 0
        while at < pick.count { v.append(row(Array(pick[at..<min(at + 4, pick.count)]))); at += 4 }
        if !me.builtIn {
            let missing = me.missing
            v.append(para((me.hold == .floating ? "Sin brazos: lo que sostiene flota a su lado. " : "Sostiene los objetos con las manos. ")
                + (missing.isEmpty ? "Tiene todas las poses."
                   : "Le faltan \(missing.count) poses; se ven con la más parecida que tenga (\(missing.prefix(4).map { $0.rawValue }.joined(separator: ", "))\(missing.count > 4 ? "…" : ""))."),
                small: true))
        }
        for (folder, why) in PetCharacter.problems {
            v.append(para("No pude leer «\(folder)»: \(why).", small: true))
        }
        v.append(row([button("Abrir la carpeta de personajes") { PetCharacter.revealFolder() }]))
        v.append(para("Cada carpeta ahí es un personaje, con sus poses en texto o en PNG (el LEEME explica cómo). "
            + "Se quedan en tu Mac: no son parte de Clad ni se suben a ningún lado. Clad viene solo con el de siempre.", small: true))

        v.append(heading("Color"))
        let colorable = me.acceptsColor
        var swatches: [NSView] = PetLook.palettes.map { c in
            let b = SettingsButton(title: c.name, target: nil, action: nil).on { [weak self] _ in
                PetLook.colorID = c.id; changed("✨"); self?.render()
            }
            b.bezelStyle = .recessed; b.setButtonType(.pushOnPushOff); b.controlSize = .small
            b.image = swatch(c.body, eyes: c.eyes); b.imagePosition = .imageLeft
            b.state = PetLook.colorID == c.id ? .on : .off
            b.isEnabled = colorable
            return b
        }
        let other = SettingsButton(title: "Otro color…", target: nil, action: nil).on { _ in ColorPicker.open(for: p) }
        other.isEnabled = colorable
        other.bezelStyle = .recessed; other.setButtonType(.pushOnPushOff); other.controlSize = .small
        if PetLook.colorID == "propio" { other.image = swatch(PetLook.custom.body, eyes: PetLook.custom.eyes); other.imagePosition = .imageLeft }
        other.state = PetLook.colorID == "propio" ? .on : .off
        swatches.append(other)
        v.append(row(Array(swatches.prefix(4))))
        v.append(row(Array(swatches.dropFirst(4))))
        v.append(para(colorable ? "«Otro color…» abre los lápices de macOS. Con colores oscuros los ojos se aclaran solos."
            : "\(me.name) tiene sus propios colores. Tu color se guarda para cuando vuelvas a uno que lo acepte.", small: true))

        v.append(heading("Tamaño"))
        v.append(row([segmented(PetLook.sizes.map { $0.label }, selected: PetLook.sizes.firstIndex { $0.id == PetLook.sizeID }) { i in
            let s = PetLook.sizes[i]
            PetLook.sizeID = s.id; p.applySize(); p.say("¡" + s.label.lowercased() + "!", 1.2)
        }]))

        v.append(heading("Reacciona al puntero"))
        let reach = PetLook.reaches.first { $0.id == PetLook.reachID }
        v.append(row([segmented(PetLook.reaches.map { $0.short }, selected: PetLook.reaches.firstIndex { $0.id == PetLook.reachID }) { [weak self] i in
            PetLook.reachID = PetLook.reaches[i].id; p.say("👀", 1); self?.render()
        }]))
        v.append(para("Desde qué distancia te sigue con la mirada y se despierta: "
            + (reach?.id == "encima" ? "casi no se mueve por el cursor." : "hasta unos \(Int(reach?.radius ?? 150)) puntos."), small: true))

        v.append(heading("Estilo del menú y el chat"))
        v.append(row([segmented(["Pixel", "Glass"], selected: UITheme.isGlass ? 1 : 0, disabled: UITheme.glassAvailable ? [] : [1]) { i in
            p.setTheme(i == 1 ? .glass : .pixel)
        }]))
        v.append(para(UITheme.glassAvailable
            ? "Glass usa el vidrio de macOS. Clad, sus globos chicos y su color son pixel en los dos."
            : "Glass necesita macOS 26 o más nuevo.", small: true))
        return v
    }

    // MARK: IA

    func aiPage() -> [NSView] {
        var v: [NSView] = [title("IA")]
        guard let p = pet else { return v }
        let hasClaude = ChatWindow.claudePath() != nil

        v.append(heading("Quién responde"))
        v.append(para("Solo opciones sin cobro extra. Sin IA, Clad igual hace lo concreto con palabras clave.", small: true))
        v.append(option(radio("Sin IA", on: !aiEnabled) { [weak self] in p.chooseAI(nil); self?.render() },
                        "Palabras clave; nada sale de tu Mac."))
        v.append(option(radio("Claude Code", on: aiEnabled && AI.provider == .claudeCode, enabled: hasClaude) { [weak self] in
            p.chooseAI(.claudeCode); self?.render()
        }, hasClaude ? "Con tu suscripción a Claude, sin cobro extra." : "Instala Claude Code y corre: claude auth login"))
        v.append(option(radio("Modelo de Apple (en este Mac)", on: aiEnabled && AI.provider == .apple, enabled: AppleModel.status == nil) { [weak self] in
            p.chooseAI(.apple); self?.render()
        }, AppleModel.status ?? "Gratis y nada sale de tu Mac, pero se equivoca más que Claude."))
        v.append(option(radio("Ollama (en este Mac)", on: aiEnabled && AI.provider == .ollama) { [weak self] in
            p.chooseAI(.ollama); self?.render()
        }, AI.ollamaModel.map { "Gratis, nada sale de tu Mac · modelo \($0)" } ?? "Gratis, nada sale de tu Mac. Necesita Ollama instalado."))

        v.append(heading("Modelo de Claude"))
        let claudeOn = aiEnabled && AI.isClaude && hasClaude
        let model = segmented(["Haiku", "Sonnet"], selected: ModelPrefs.sonnet ? 1 : 0) { i in
            ModelPrefs.sonnet = i == 1; p.chat.updateTitle(); p.say(i == 1 ? "🧠 sonnet" : "🧠 haiku", 1.5)
        }
        model.isEnabled = claudeOn
        v.append(row([NSTextField(labelWithString: "Modelo:"), model]))
        v.append(para("Haiku es rápido y los textos largos igual van a Sonnet. Sonnet es mejor para lo difícil, pero gasta más cuota.", small: true))
        let effort = segmented(ModelPrefs.efforts.map { $0.label }, selected: ModelPrefs.efforts.firstIndex { $0.id == ModelPrefs.effort }) { i in
            let e = ModelPrefs.efforts[i]
            ModelPrefs.effort = e.id; p.chat.updateTitle(); p.say("🧠 " + e.label.lowercased(), 1.5)
        }
        effort.isEnabled = claudeOn
        v.append(row([NSTextField(labelWithString: "Esfuerzo:"), effort]))
        v.append(para(claudeOn ? "Bajo responde más rápido; alto piensa más, tarda y gasta más."
                      : (!aiEnabled ? "La IA está apagada." : "Solo con Claude Code."), small: true))
        return v
    }

    // MARK: Archivos

    func filesPage() -> [NSView] {
        var v: [NSView] = [title("Archivos")]
        guard let p = pet else { return v }

        v.append(heading("Cómo ordeno"))
        v.append(para("Lo que hace Archivos → Ordenar en el menú. Tus reglas van siempre primero. "
            + "Para una vez distinta, pídelo en el chat: «ordena descargas por fecha».", small: true))
        for m in Organize.Preferred.allCases {
            var note = m.detail
            if m == .learned && Learned.ready.isEmpty { note += " Todavía no me enseñas categorías (ver «Lo que me enseñaste»)." }
            v.append(option(radio(m.label, on: Organize.preferred == m) { [weak self] in
                Organize.preferred = m; self?.render()
            }, note))
        }

        v.append(heading("Carpetas vigiladas y reglas"))
        let roots = Organize.roots
        let rules = Rules.current.rules.count
        v.append(para((roots.isEmpty ? "No vigilo ninguna carpeta, así que no ordeno nada." : "Vigilo " + Unused.rootNames + ": solo ahí ordeno y sugiero papelera.")
            + " " + (rules == 0 ? "Todavía no escribes reglas." : "Tienes \(rules) regla(s) en reglas.txt.")))
        v.append(row([button("Editar reglas y carpetas…") { RulesWindow.shared.show(pet: p) }]))

        v.append(heading("Tarjeta SD"))
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.controlSize = .small
        let presets = Offload.presets
        pop.addItems(withTitles: presets.map { "Más de " + Offload.human($0) })
        let custom = !presets.contains(Offload.threshold)
        pop.addItem(withTitle: custom ? "Otro: más de " + Offload.human(Offload.threshold) + "…" : "Otro tamaño…")
        pop.selectItem(at: presets.firstIndex(of: Offload.threshold) ?? presets.count)
        let a = act { [weak self] c in
            let i = (c as! NSPopUpButton).indexOfSelectedItem
            if i < presets.count { p.setThreshold(presets[i]) } else { p.customThreshold() }
            self?.render()
        }
        pop.target = a; pop.action = #selector(SettingsAction.fire(_:))
        v.append(row([NSTextField(labelWithString: "Mando a la tarjeta los archivos de:"), pop]))
        v.append(para("Busco en Escritorio, Descargas, Documentos, Películas y tus carpetas vigiladas. "
            + "Borrar el original del Mac siempre pide tu sí.", small: true))
        return v
    }

    // MARK: Sobre ti

    func profilePage() -> [NSView] {
        var v: [NSView] = [title("Sobre ti")]
        guard let p = pet else { return v }
        v.append(para("Lo único que Clad sabe de ti es lo que escribes aquí. Va solo al chat, como una línea; nunca a correos, notas ni páginas. "
            + "Tus carpetas frecuentes y los destinos por tipo nunca salen de tu Mac."))
        if let pr = Profile.current {
            var lines: [String] = []
            if !pr.name.isEmpty { lines.append("Nombre: " + pr.name) }
            lines.append("Respuestas: " + (pr.short ? "cortas y directas" : "con un poco de explicación"))
            if !pr.about.isEmpty { lines.append("Sobre ti: " + pr.about) }
            if !pr.folders.isEmpty { lines.append("Carpetas frecuentes: \(pr.folders.count)") }
            if !pr.destinations.isEmpty { lines.append("Destinos por tipo al ordenar el Escritorio: \(pr.destinations.count)") }
            v.append(para(lines.joined(separator: "\n"), small: true))
        } else {
            v.append(para("Todavía no me cuentas nada. Es opcional.", small: true))
        }
        v.append(row([button(Profile.exists ? "Editar Sobre ti…" : "Contarte algo de mí…") { p.openProfile() }]))
        return v
    }
}
