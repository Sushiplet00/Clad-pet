import Cocoa

// MARK: - La mascota

final class Pet: NSView {
    unowned let win: NSWindow
    var center: CGPoint                         // punto entre los pies, en coordenadas de pantalla
    var target: CGPoint
    var mood: Mood = .lounge
    var activity: Activity = .walking
    var activityUntil: CFTimeInterval = 0
    var corner = CGPoint.zero
    var desktopFree = false                     // hay espacio libre de ventanas: pasea por él
    var obstacles: [NSRect] = []                // ventanas de otras apps en su pantalla (solo posición y tamaño)
    var nextFreeCheck: CFTimeInterval = 0
    var roamTarget: CGPoint?
    var roamSpeed: CGFloat = 60
    var lastStop: Activity = .walking
    var media: Media = .none
    var napping: Bool { mood == .lounge && activity == .nap }
    var onPhone: Bool { mood == .lounge && activity == .phone && media != .music }
    var reading: Bool { mood == .lounge && activity == .book && media != .music }
    var lastInteraction = CACurrentMediaTime()
    var webLevel: CGFloat = 0                  // 0 = sin tela de araña, 1 = tela completa con araña
    var prank: Prank?                          // travesura en curso (ver Pet/Pranks.swift)
    lazy var prankClock = PrankClock(pet: self)
    lazy var weatherClock = WeatherClock(pet: self)
    var webClock: Double = 0, webClockLast: CFTimeInterval = 0      // segundos de Mac quieto (ver Support/Extras.swift)
    /// Red: mientras no haya, un globo "sin internet" sobre la cabeza
    lazy var net: NetWatch = {
        let n = NetWatch()
        n.onChange = { [weak self] down in if down { self?.hopV = 3 } else { self?.say("✓ volvió internet", 2) } }
        return n
    }()
    var until: CFTimeInterval = 0
    var restUntil: CFTimeInterval = 0
    var t: CFTimeInterval = 0
    var look = (x: 0, y: 0)
    var lastMouse = NSEvent.mouseLocation
    var lastMouseMove = CACurrentMediaTime()
    var bubble: String?
    let bubbleWin = BubbleWindow()

    /// Coloca el globo sobre la cabeza (sigue los saltos)
    func updateBubble() {
        let head = 12 * U + (hop / U).rounded() * U - (sitting ? 2 * U : 0) + (sleepMode ? 4 * U : 0) + (prankPose == .parachute ? 10 * U : 0)   // sobre la cabeza (o el gorro, o el paracaídas)
        // con el chat abierto, lo que dice va en el chat: el globo chico se esconde y el chat sigue a Clad
        let chatOpen = chat.panel.isVisible
        let shown = bubble ?? (net.down ? "■ sin internet" : nil)
        bubbleWin.update(text: chatOpen ? nil : shown, headTop: CGPoint(x: center.x, y: center.y + head))
        if chatOpen { chat.follow() }
    }
    var bubbleUntil: CFTimeInterval = 0
    var hop: CGFloat = 0, hopV: CGFloat = 0
    var walking = false, sitting = false
    var dragOffset = CGPoint.zero
    var dragged = false
    var thinking = false
    var nextMediaCheck: CFTimeInterval = 0, nextBeat: CFTimeInterval = 0, nextChatter: CFTimeInterval = 0
    var audioOnSecs = 0, audioOffSecs = 0, soundOn = false
    lazy var chat = ChatWindow(pet: self)
    lazy var radial = RadialMenu(pet: self)       // menú del clic derecho
    lazy var sense = ContextSense(pet: self)      // qué estás haciendo (sin mirar la pantalla)
    var presenting = false                         // presentando o en llamada: no ofrece nada
    lazy var dictation = Dictation(pet: self)     // notas dictadas (micrófono solo mientras se ve que escucha)
    var onDictationChange: (() -> Void)?
    var menuOpen = false
    var sleepMode = false                          // modo dormir: no reacciona a nada hasta un clic izquierdo
    var sleepStart: CFTimeInterval = 0
    var justWoke = false
    var cameraStart: CFTimeInterval = -10          // cuándo sacó la cámara
    var camera: Bool { t - cameraStart < 2.2 }

    /// ¡Captura de pantalla! Saca la cámara, apunta y dispara el flash
    func snap() {
        guard mood != .clean && mood != .held && !sleepMode else { return }
        cameraStart = CACurrentMediaTime(); hopV = 4
        t = cameraStart
        lastInteraction = cameraStart
        if napping { activity = .phone; activityUntil = cameraStart + 20 }   // la captura lo despierta
    }
    /// Qué saca para trabajar (mood == .clean). broom = escoba, brush = pincel, box = caja con la tarjeta SD,
    /// parcel = la misma caja sin la tarjeta (correos), trash = papelera, laptop = sentado en su laptop (calendario)
    enum Tool { case broom, brush, box, parcel, trash, laptop }
    var grabbedWhileWorking = false                // lo tomaste mientras trabajaba: al soltarlo sigue con lo suyo
    var tool: Tool = .broom
    var paintColor = orange                        // color que lleva el pincel
    var workQueue: [() -> Void] = []               // un paso por archivo o carpeta, mientras barre o pinta
    var onWorkFinished: ((CFTimeInterval) -> Void)?
    var tidyDone: [Move] = [], tidyFailed = 0, tidyCreated = Set<String>(), tidyWhere = ""
    var tidyEntry = ""                            // fila de Lo último que hice que se va llenando archivo por archivo
    var painted: [Paint.Change] = [], paintedNames: [String] = []
    var nextTidyStep: CFTimeInterval = 0, tidyUntil: CFTimeInterval = 0, tidyInterval = 0.2
    var tidyOrigin = CGPoint.zero, sweepDir: CGFloat = 1
    var onTidyDone: ((String) -> Void)?

    /// Saca la escoba y ordena ~/Desktop en carpetas por tipo
    func startTidy(in folders: [URL]? = nil, done: @escaping (String) -> Void) {
        guard mood != .clean else { return }
        if sleepMode { done("Estoy durmiendo 😴 Despiértame con un clic y lo hago."); return }
        var moves: [Move] = []
        let where_ = folders.map { $0.count == 1 ? "\"\($0[0].lastPathComponent)\"" : "esas carpetas" } ?? "tu escritorio"
        do {
            if let fs = folders { for f in fs { moves += try Tidy.plan(in: f) } } else { moves = try Tidy.plan() }
        } catch let e as Watched.NotWatched {
            say("🙅", 1.5); done(e.localizedDescription); return
        } catch {
            say("?", 1.5); done(readFailure(where_, error)); return
        }
        if moves.isEmpty { say("✨", 1.5); done("\(where_.prefix(1).uppercased() + where_.dropFirst()) ya está ordenado ✨ (no hay archivos sueltos)."); return }
        tidyDone = []; tidyFailed = 0; tidyCreated = []
        tidyWhere = folders.map { $0.count == 1 ? Watched.name($0[0]) : "\($0.count) carpetas" } ?? Watched.name(Tidy.desktop)
        // La fila del historial se crea antes y se completa archivo por archivo (igual que la SD): si Clad se cierra
        // o se cae a la mitad, lo que alcanzó a mover igual queda en Lo último que hice
        let entry = HistoryEntry(kind: .tidy, title: "Ordené 0 archivo(s) de \(tidyWhere) por tipo")
        History.add(entry)
        tidyEntry = entry.id
        workQueue = moves.map { m in { [unowned self] in
            if Tidy.perform(m, created: &self.tidyCreated) {
                self.tidyDone.append(m)
                let n = self.tidyDone.count, dirs = Array(self.tidyCreated), w = self.tidyWhere
                History.update(entry.id) { $0.moves.append(m); $0.createdDirs = dirs; $0.title = "Ordené \(n) archivo(s) de \(w) por tipo" }
            } else { self.tidyFailed += 1 }
        } }
        onWorkFinished = { [unowned self] now in self.finishTidy(now) }
        startWork(.broom, steps: moves.count)
        say("🧹", 1.5); onTidyDone = done
    }

    /// Empieza a trabajar (barrer o pintar) de un lado a otro, un paso cada tanto
    func startWork(_ t: Tool, steps: Int) {
        tool = t
        tidyInterval = min(0.5, max(0.05, 6.0 / Double(max(steps, 1))))
        let now = CACurrentMediaTime()
        nextTidyStep = now + 0.8
        tidyUntil = now + max(3.0, 0.8 + tidyInterval * Double(steps) + 0.5)
        tidyOrigin = center; sweepDir = 1
        mood = .clean
    }

    /// Saca el pincel y le pone etiqueta de color a cada carpeta del escritorio según lo que tiene
    func startPaint(done: @escaping (String) -> Void) {
        guard mood != .clean else { return }
        if sleepMode { done("Estoy durmiendo 😴 Despiértame con un clic y lo hago."); return }
        let plan: (jobs: [Paint.Job], skipped: Int)
        do { plan = try Paint.plan() } catch {
            say("?", 1.5); done(readFailure("tu escritorio", error)); return
        }
        if plan.jobs.isEmpty {
            say("?", 1.5)
            done(plan.skipped > 0 ? "Revisé \(plan.skipped) carpeta(s), pero todas tienen cosas muy mezcladas, así que no les puse color."
                                  : "No hay carpetas en tu escritorio para pintar.")
            return
        }
        painted = []; paintedNames = []
        // Se anota carpeta por carpeta: si Clad se cierra a la mitad, los colores puestos igual se pueden quitar
        let entry = HistoryEntry(kind: .paint, title: "Pinté 0 carpeta(s) del Escritorio")
        History.add(entry)
        workQueue = plan.jobs.map { job in { [unowned self] in
            if let c = Paint.palette[job.kind] { self.paintColor = c.color }
            if let ch = Paint.apply(job) {
                self.painted.append(ch)
                self.paintedNames.append("\(job.url.lastPathComponent) → \(Paint.palette[job.kind]!.name.lowercased())")
                let n = self.painted.count
                History.update(entry.id) { $0.tags.append(ch); $0.title = "Pinté \(n) carpeta(s) del Escritorio" }
            }
        } }
        onWorkFinished = { [unowned self] now in
            if self.painted.isEmpty { History.remove(entry.id) }
            var msg = "¡Listo! Pinté \(self.painted.count) carpeta(s):\n" + self.paintedNames.map { "• " + $0 }.joined(separator: "\n")
            if plan.skipped > 0 { msg += "\n\(plan.skipped) carpeta(s) tienen cosas muy mezcladas y las dejé sin color." }
            msg += "\nPara quitarlos: clic derecho → Clad → Lo último que hice (o escríbeme \"quita los colores de las carpetas\")."
            self.mood = .happy; self.until = now + 1.5; self.hopV = 5; self.say("✨", 2)
            done(msg)
        }
        paintColor = Paint.palette[plan.jobs[0].kind]?.color ?? orange
        startWork(.brush, steps: plan.jobs.count)
        say("🎨", 1.5)
    }

    /// Trabajo pesado (copiar a la SD) en segundo plano mientras él camina cargando una caja
    func startBackground(_ t: Tool, _ emoji: String, work: @escaping () -> String, done: @escaping (String) -> Void) {
        tool = t
        workQueue = []
        tidyOrigin = center; sweepDir = 1
        tidyUntil = .infinity
        mood = .clean
        say(emoji, 1.5)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let msg = work()
            DispatchQueue.main.async {
                guard let self else { return }
                self.onWorkFinished = { [weak self] now in
                    guard let self else { return }
                    self.mood = .happy; self.until = now + 1.5; self.hopV = 5; self.say("✨", 2)
                    done(msg)
                }
                self.tidyUntil = 0
            }
        }
    }

    /// Mueve los archivos del plan a la tarjeta, uno por uno
    func startOffload(_ plan: Offload.Plan, done: @escaping (String) -> Void) {
        if sleepMode { done("Estoy durmiendo 😴 Despiértame con un clic y lo hago."); return }
        guard mood != .clean else { done("Estoy ocupado con otra cosa, espérame un poquito."); return }
        let total = plan.items.count
        // La fila del historial se crea antes y se completa archivo por archivo: si algo se corta a la mitad,
        // igual queda anotado qué archivos ya están en la tarjeta y de dónde venían
        let entry = HistoryEntry(kind: .sd, title: "Mandé archivos pesados a \"\(plan.cardName)\"")
        History.add(entry)
        startBackground(.box, "📦", work: {
            var moved: [Move] = [], failed: [String] = [], bytes: Int64 = 0
            for (n, i) in plan.items.enumerated() {
                DispatchQueue.main.async { self.say("📦 \(n + 1)/\(total)", 30) }
                if let m = Offload.move(i, card: plan.card) {
                    moved.append(m); bytes += i.size
                    let count = moved.count
                    DispatchQueue.main.sync {
                        History.update(entry.id) { $0.moves.append(m); $0.title = "Mandé \(count) archivo(s) a \"\(plan.cardName)\"" }
                    }
                }
                else { failed.append(i.url.lastPathComponent) }
            }
            if moved.isEmpty { DispatchQueue.main.sync { History.save(History.entries.filter { $0.id != entry.id }) } }
            var msg = "¡Listo! Mandé \(moved.count) archivo(s) a \"\(plan.cardName)\" y liberé \(Offload.human(bytes)) en tu Mac.\nQuedaron en la carpeta \"Clad\" de la tarjeta, ordenados por tipo y año."
            if !failed.isEmpty { msg += "\nNo pude mover \(failed.count) (los dejé donde estaban): " + failed.prefix(5).joined(separator: ", ") }
            if !failed.isEmpty && !FileManager.default.fileExists(atPath: plan.card.path) {
                msg += "\nLa tarjeta se desconectó a mitad de camino: lo que alcancé a mover está anotado, y lo demás sigue en tu Mac sin tocar."
            }
            msg += "\nPara traerlos de vuelta (con la tarjeta conectada): clic derecho → Clad → Lo último que hice."
            return msg
        }, done: done)
    }

    func startCacheClean(_ entries: [CacheClean.Entry], done: @escaping (String) -> Void) {
        if sleepMode { done("Estoy durmiendo 😴 Despiértame con un clic y lo hago."); return }
        guard mood != .clean else { done("Estoy ocupado con otra cosa, espérame un poquito."); return }
        startBackground(.broom, "🧹", work: {
            let r = CacheClean.run(entries)
            var msg = "¡Listo! Limpié la caché de \(entries.count) app(s) y liberé \(Offload.human(r.freed))."
            if r.failed > 0 { msg += " \(r.failed) archivo(s) estaban protegidos por macOS y los dejé." }
            msg += "\nLas apps la vuelven a crear de a poco cuando la necesitan, así que es normal que la próxima vez abran un poquito más lento."
            return msg
        }, done: done)
    }

    func startOffloadUndo(done: @escaping (String) -> Void) {
        if sleepMode { done("Estoy durmiendo 😴 Despiértame con un clic y lo hago."); return }
        guard mood != .clean else { done("Estoy ocupado con otra cosa, espérame un poquito."); return }
        let ids = History.entries.filter { $0.kind == .sd && !$0.undone }.map { $0.id }
        guard !ids.isEmpty else { done("No hay archivos míos en la tarjeta para traer de vuelta."); return }
        bringBackFromCard(ids, done: done)
    }

    /// Trae de la tarjeta lo de esas filas del historial, en segundo plano con la caja
    func bringBackFromCard(_ ids: [String], done: @escaping (String) -> Void) {
        let batches = ids.compactMap { History.entry($0) }.map { ($0.id, $0.moves) }
        startBackground(.box, "📦", work: {
            var ok = 0, missing = 0, failed = 0
            for (id, moves) in batches {
                let base = ok
                let r = Offload.bringBack(moves) { n in DispatchQueue.main.async { self.say("📦 \(base + n)", 30) } }
                ok += r.ok; missing += r.missing; failed += r.failed
                DispatchQueue.main.sync {
                    History.update(id) { e in
                        if r.left.isEmpty { e.undoneAt = Date(); e.note = nil }
                        else { e.moves = r.left; e.note = "Faltan \(r.left.count) en la tarjeta" + (r.missing > 0 ? " (¿está conectada?)" : "") }
                    }
                }
            }
            var msg = "Traje de vuelta \(ok) archivo(s) a su lugar."
            if missing > 0 { msg += " \(missing) no los encontré en la tarjeta (¿está conectada?); lo intento de nuevo cuando me lo pidas." }
            if failed > 0 { msg += " \(failed) no se pudieron copiar enteros, así que siguen en la tarjeta." }
            return msg
        }, done: done)
    }

    /// Deshace una fila de "Lo último que hice". Lo de la tarjeta va en segundo plano; lo demás es al tiro.
    func undoHistory(_ id: String, done: @escaping (String) -> Void) {
        guard let e = History.entry(id), !e.undone else { done("Eso ya está deshecho."); return }
        if sleepMode { done("Estoy durmiendo 😴 Despiértame con un clic y lo hago."); return }
        guard mood != .clean else { done("Estoy ocupado con otra cosa, espérame un poquito."); return }
        switch e.kind {
        case .sd:
            bringBackFromCard([id], done: done)
        case .paint:
            let n = Paint.revert(e.tags)
            History.update(id) { $0.undoneAt = Date() }
            say("↩️", 1.5); hopV = 4
            done(n > 0 ? "Les quité los colores a \(n) carpeta(s); quedaron con las etiquetas que tenían antes."
                       : "Esas carpetas ya no están, así que no había colores que quitar.")
        case .trash:
            let r = History.revertMoves(e.moves, createdDirs: [])
            History.finish(id, r)
            say("↩️", 1.5); hopV = 4
            done(History.message(r, verb: "Saqué de la papelera y devolví").replacingOccurrences(of: "no estaban donde los dejé", with: "no estaban en la papelera"))
        case .tidy, .organize, .rules:
            let r = History.revertMoves(e.moves, createdDirs: e.createdDirs)
            History.finish(id, r)
            say("↩️", 1.5); hopV = 4
            done(History.message(r))
        }
    }

    /// Lo más nuevo sin deshacer de esos tipos (para las frases del chat: "deshaz el orden del escritorio")
    func undoLatest(_ kinds: Set<HistoryEntry.Kind>, none: String, done: @escaping (String) -> Void) {
        guard let e = History.latest(kinds) else { done(none); return }
        undoHistory(e.id) { msg in
            let more = History.canUndo(kinds) ? " Todavía queda algo anterior para deshacer en Lo último que hice." : ""
            done(msg + more)
        }
    }

    func undoPaint(done: @escaping (String) -> Void) { undoLatest([.paint], none: "No hay colores míos que quitar.", done: done) }

    func finishTidy(_ now: CFTimeInterval) {
        if tidyDone.isEmpty { History.remove(tidyEntry) }         // ya se fue anotando archivo por archivo
        let folders = Set(tidyDone.map { FileSearch.pretty(URL(fileURLWithPath: $0.to).deletingLastPathComponent()) })
        let ruled = tidyDone.filter(Tidy.byRule).count
        var msg = "¡Listo! Ordené \(tidyDone.count) archivo(s) en: \(folders.sorted().joined(separator: ", "))."
        if ruled > 0 { msg += " \(ruled) siguieron tus reglas." }
        if tidyFailed > 0 { msg += " \(tidyFailed) no se pudieron mover." }
        msg += "\nSi no te gusta: clic derecho → Clad → Lo último que hice."
        mood = .happy; until = now + 1.5; hopV = 5; say("✨", 2)
        onTidyDone?(msg); onTidyDone = nil
    }

    func undoTidy(done: @escaping (String) -> Void) { undoLatest([.tidy], none: "No hay orden por tipo que deshacer.", done: done) }

    init(window: NSWindow, start: CGPoint) {
        win = window; center = start; target = start
        super.init(frame: NSRect(x: 0, y: 0, width: W, height: H))
        registerForDraggedTypes([.fileURL])
        _ = prankClock; _ = weatherClock          // travesuras y clima miran la hora cada 30 s
        enterLounge()
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Se va a la esquina inferior más cercana a descansar
    func enterLounge() {
        mood = .lounge; activity = .walking
        let a = area()
        corner = CGPoint(x: center.x < a.midX ? a.minX + W / 2 + 6 : a.maxX - W / 2 - 6, y: a.minY)
    }

    /// Elige qué hacer en su esquina. La siesta sale sola si llevas 45 s sin mover el mouse, pero solo al cambiar
    /// de actividad (antes interrumpía cualquier cosa, y casi solo se veían el celular, el libro y la siesta).
    func startCalm(_ now: CFTimeInterval, excluding current: Activity) {
        let canNap = media == .none && !thinking && !dictation.listening && !typing
        if canNap && current != .nap && now - lastMouseMove > 45 && Double.random(in: 0..<1) < 0.22 {
            activity = .nap
        } else {
            activity = sense.pickCalm(excluding: current)      // lo que estás haciendo pesa (ver ContextSense)
        }
        switch activity {
        case .nap: activityUntil = now + .random(in: 20...60)
        case .sweep: activityUntil = now + .random(in: 12...20); say("🧹", 1.2)
        case .rope: activityUntil = now + .random(in: 6...12); say("¡hop!", 1)
        case .away: activityUntil = now + .random(in: 20...40)
        case .book: activityUntil = now + .random(in: 20...45); say("📖", 1.2)
        default: activityUntil = now + .random(in: 20...45); say("📱", 1.2)
        }
    }

    // MARK: Paseo libre (escritorio despejado)

    /// Cada 2 s mira las ventanas de su pantalla y pasea por el espacio que dejan libre (sin ventanas, por toda la
    /// pantalla). Si queda muy poco espacio, vuelve a su esquina. Si una ventana se le pone encima, se corre.
    /// Con "No molestar", presentando, en modo DJ o con video se queda en su lugar.
    func checkDesktopFree(_ now: CFTimeInterval) {
        nextFreeCheck = now + 2
        let allowed = !ContextSense.quiet && !presenting && !djMode && media != .video
        obstacles = allowed ? FrontApp.otherWindows(on: area()) : []
        let free = allowed && freeFraction() >= 0.08
        if free && desktopFree {
            // Movieron o abrieron una ventana: si quedó tapado o su destino quedó tapado, busca otro lugar
            if !spotIsFree(center) && activity != .walking { activity = .walking; roamTarget = nil }
            if let t = roamTarget, !spotIsFree(t) || !pathIsFree(center, t) { roamTarget = nil }
        }
        guard free != desktopFree else { return }
        desktopFree = free
        if free {
            if activity != .nap || !spotIsFree(center) { activity = .walking; roamTarget = nil }   // si duerme en un lugar libre, lo deja
        } else {
            roamTarget = nil
            enterLounge()                              // casi sin espacio libre: a su esquina, como siempre
        }
    }

    /// El rectángulo que ocupa parado en ese punto, con un poco de margen
    func bodyRect(at p: CGPoint) -> NSRect { NSRect(x: p.x - W / 2 - 8, y: p.y - 4, width: W + 16, height: 12 * U + 12) }

    /// ¿Ahí no tapa ninguna ventana?
    func spotIsFree(_ p: CGPoint) -> Bool { !obstacles.contains { $0.intersects(bodyRect(at: p)) } }

    /// ¿Puede caminar en línea recta sin pasar por encima de una ventana? (no cuentan las que ya tiene encima al salir)
    func pathIsFree(_ from: CGPoint, _ to: CGPoint) -> Bool {
        let blocking = obstacles.filter { !$0.intersects(bodyRect(at: from)) }
        // Se revisa la franja entre cada par de puntos (la unión de los dos rectángulos), no solo los puntos:
        // en diagonal, cerca de la esquina de una ventana, un punto y el siguiente pueden quedar libres y el camino no
        let steps = max(1, Int(hypot(to.x - from.x, to.y - from.y) / 20))
        func at(_ i: Int) -> NSRect {
            let t = CGFloat(i) / CGFloat(steps)
            return bodyRect(at: CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
        }
        return (0..<steps).allSatisfy { i in
            let r = at(i).union(at(i + 1))
            return !blocking.contains { $0.intersects(r) }
        }
    }

    /// Qué parte de la pantalla está libre de ventanas (muestreo en grilla)
    func freeFraction() -> Double {
        guard !obstacles.isEmpty else { return 1 }
        let a = area(), n = 16
        var free = 0
        for i in 0..<n { for j in 0..<n {
            let p = CGPoint(x: a.minX + W / 2 + (a.width - W) * CGFloat(i) / CGFloat(n - 1),
                            y: a.minY + max(a.height - H, 0) * CGFloat(j) / CGFloat(n - 1))
            if spotIsFree(p) { free += 1 }
        } }
        return Double(free) / Double(n * n)
    }

    /// Un lugar libre al azar, lejos de donde está y al que pueda llegar sin cruzar ventanas. nil si no encuentra.
    func randomSpot() -> CGPoint? {
        let a = area()
        let minX = a.minX + W / 2 + 10, maxX = a.maxX - W / 2 - 10
        let minY = a.minY, maxY = max(a.minY, a.maxY - H - 10)
        let far = min(a.width, a.height) / 3
        var fallback: CGPoint?
        for _ in 0..<60 {
            let p = CGPoint(x: .random(in: minX...maxX), y: .random(in: minY...maxY))
            guard spotIsFree(p), pathIsFree(center, p) else { continue }
            if hypot(p.x - center.x, p.y - center.y) >= far { return p }
            if fallback == nil && hypot(p.x - center.x, p.y - center.y) > 40 { fallback = p }
        }
        return fallback
    }

    /// Camina a un lugar, se detiene a hacer algo un rato (celular, libro, mirar alrededor, saltitos o una siesta)
    /// y sigue a otro. Las paradas no se repiten seguidas.
    func roam(_ now: CFTimeInterval) -> (CGPoint?, CGFloat) {
        let canNap = media == .none && !thinking && !dictation.listening
        if activity == .walking {
            if roamTarget == nil { roamTarget = randomSpot(); roamSpeed = .random(in: 45...85) }
            guard let t = roamTarget else {
                // No hay a dónde ir sin cruzar una ventana: se queda mirando alrededor y vuelve a intentar
                activity = .look; lastStop = .look; activityUntil = now + 4
                return (nil, 0)
            }
            let gx = t.x - center.x
            if hypot(gx, t.y - center.y) > 3 {
                if abs(gx) > 4 { look = (gx > 0 ? 1 : -1, 0) }        // mira hacia donde camina
                return (t, roamSpeed)
            }
            roamTarget = nil
            // Llegó: a veces sigue de largo, casi siempre se detiene a hacer algo
            if Double.random(in: 0..<1) < 0.2 { return (nil, 0) }
            var options: [(Activity, Double)] = [(.phone, 1), (.book, 1), (.look, 1.2), (.play, 0.8), (.sweep, 0.8), (.rope, 0.8)]
            if canNap && now - lastMouseMove > 30 { options.append((.nap, 0.6)) }
            options = options.filter { $0.0 != lastStop }
            var r = Double.random(in: 0..<options.reduce(0) { $0 + $1.1 })
            var pick = Activity.look
            for (a, w) in options { if r < w { pick = a; break }; r -= w }
            activity = pick; lastStop = pick
            activityUntil = now + (pick == .nap ? .random(in: 25...50) : pick == .play ? .random(in: 3...5)
                                   : pick == .rope ? .random(in: 5...9) : .random(in: 7...15))
            switch pick {
            case .phone: say("📱", 1)
            case .book: say("📖", 1)
            case .play: say(["¡wii!", "♪", "¡hop!"].randomElement()!, 1)
            case .sweep: say("🧹", 1)
            case .rope: say("¡hop!", 1)
            case .look: if Bool.random() { say(["?", "👀", "hmm"].randomElement()!, 1) }
            default: break
            }
            return (nil, 0)
        }
        // Haciendo algo en su parada
        if activity == .nap && !canNap { activityUntil = now }
        if now > activityUntil { activity = .walking; return (nil, 0) }
        switch activity {
        case .phone: sitting = true; look = (0, 0)
        case .book: sitting = true; look = (Int(now * 1.5) % 3 - 1, 0)
        case .nap: sitting = true
        case .look:
            sitting = Int(activityUntil) % 2 == 0                  // a veces de pie, a veces sentado
            let phase = Int(now * 0.8) % 4                         // izquierda, arriba, derecha, abajo
            look = [(-1, 0), (0, 1), (1, 0), (0, -1)][phase]
        case .play:
            if hop == 0 { hopV = .random(in: 3.5...5) }            // saltitos seguidos
        case .sweep, .rope: sitting = false
        default: break
        }
        return (nil, 0)
    }

    // MARK: Lógica

    func area() -> NSRect {
        (NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main!).visibleFrame
    }

    func pickTarget() {
        let a = area()
        target = CGPoint(x: .random(in: a.minX + W ... a.maxX - W),
                         y: .random(in: a.minY ... a.maxY - H))
    }

    func clamp() {
        let a = area()
        center.x = min(max(center.x, a.minX + W / 2), a.maxX - W / 2)
        center.y = min(max(center.y, a.minY), a.maxY - H)
    }

    func say(_ s: String, _ secs: Double) {
        bubble = s; bubbleUntil = CACurrentMediaTime() + secs
    }

    func checkMedia(_ now: CFTimeInterval) {
        guard now > nextMediaCheck else { return }
        nextMediaCheck = now + 1
        // Pide 2 s seguidos de audio para empezar y 3 s de silencio para parar (ignora sonidos del sistema)
        if audioPlaying() { audioOnSecs += 1; audioOffSecs = 0 } else { audioOffSecs += 1; audioOnSecs = 0 }
        if audioOnSecs >= 2 { soundOn = true }
        if audioOffSecs >= 3 { soundOn = false }
        let new: Media = !soundOn ? .none : (videoPlaying() ? .video : .music)
        if new != media {
            media = new
            switch new {
            case .music: say("🎧", 1.5)
            case .video: say("🍿", 2)
            case .none: break
            }
        }
    }

    @objc func tick() {
        let now = CACurrentMediaTime(); t = now
        let dt: CGFloat = 1.0 / 60
        let m = NSEvent.mouseLocation
        let mSpeed = hypot(m.x - lastMouse.x, m.y - lastMouse.y) / dt
        if mSpeed > 5 { lastMouseMove = now }
        lastMouse = m
        checkMedia(now)

        let body = CGPoint(x: center.x, y: center.y + 7 * U)
        let dx = m.x - body.x, dy = m.y - body.y, d = hypot(dx, dy)
        look = (dx > 15 ? 1 : dx < -15 ? -1 : 0, dy > 15 ? 1 : dy < -15 ? -1 : 0)

        // ¿Estás arrastrando archivos? (el portapapeles de arrastre cambia cuando empieza un arrastre)
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        let dragPB = NSPasteboard(name: .drag)
        if pressed && !wasPressed { pressCount = dragPB.changeCount }
        if pressed && mood != .held && !sleepMode && mood != .clean && dragPB.changeCount != pressCount
            && dragPB.types?.contains(.fileURL) == true {
            if !catching { catching = true; if d < 400 { say("🙌", 2) } }
        } else if !pressed {
            catching = false
        }
        wasPressed = pressed

        // Modo dormir: se queda quieto y dormido, sin reaccionar al cursor, la música ni nada más
        if sleepMode {
            sitting = false; walking = false            // de pie con su gorro de pijama (como en la hoja de sprites)
            hop += hopV; hopV -= 0.5
            if hop <= 0 { hop = 0; hopV = 0 }
            if now - sleepStart > 1.5 { say(Int(now) % 2 == 0 ? "z" : "zZ", 1) }
            updateWeb(now)
            win.setFrameOrigin(NSPoint(x: center.x - W / 2, y: center.y))
            if bubble != nil && now > bubbleUntil { bubble = nil }
            updateBubble()
            let bodyRect = NSRect(x: center.x - W / 2, y: center.y, width: W, height: 12 * U)
            win.ignoresMouseEvents = !bodyRect.contains(m)          // solo se puede hacer clic sobre él
            needsDisplay = true
            return
        }

        sense.step(now)                                 // contexto: una vez por segundo (ver ContextSense)

        // Cambios de ánimo
        if mood != .held && mood != .clean {
            if (mood == .scared || mood == .happy) && now > until { enterLounge() }
            if media == .video && (mood == .lounge || mood == .chase) { mood = .watch }
            if media != .video && mood == .watch { enterLounge() }
            if (mood == .lounge || mood == .chase) && prank == nil {
                if d < min(70, PetLook.reach) && mSpeed > 2500 && !napping { mood = .scared; until = now + 1.2; hopV = 5; say("!!", 1.2) }
                else if d < PetLook.reach {                  // Ajustes → Apariencia → Reacciona al puntero
                    if napping { hopV = 4; say("!", 1) }     // lo despiertas al acercarte
                    mood = .chase
                } else if mood == .chase { enterLounge() }
            }
        }

        // Tela de araña: a los 45 min sin teclado ni mouse en todo el Mac (ver Support/Extras.swift)
        if mood == .chase || mood == .held || mood == .clean || thinking { lastInteraction = now }
        updateWeb(now)

        // Movimiento
        var goal: CGPoint?
        var speed: CGFloat = 0
        sitting = false
        if mood == .lounge && now >= nextFreeCheck { checkDesktopFree(now) }
        switch mood {
        case .lounge:
            if let v = sense.visitSpot {
                // Se acerca a lo que escribes para ofrecer ayuda (💡), sin tapar tu ventana. Si escribes, se va.
                if hypot(v.x - center.x, v.y - center.y) > 3 { goal = v; speed = 90 } else { look = (0, 1); sitting = true }
            } else if desktopFree {
                (goal, speed) = roam(now)
            } else if activity == .walking {
                if hypot(corner.x - center.x, corner.y - center.y) > 3 { goal = corner; speed = 70 }
                else { startCalm(now, excluding: .nap) }
            } else {
                // Va cambiando: celular, libro, siesta, barrer, la cuerda o el cartel "VUELVO PRONTO"
                if now > activityUntil { startCalm(now, excluding: activity) }
                let canNap = media == .none && !thinking && !dictation.listening
                if activity == .nap && !canNap { activity = Bool.random() ? .phone : .book; activityUntil = now + 30 }
                let standing = [.sweep, .rope, .away].contains(activity) && media != .music
                sitting = !standing                // con música se sienta a disfrutarla con audífonos
                if onPhone { look = (0, 0) }       // mira el celular por encima
                if reading { look = (Int(now * 1.5) % 3 - 1, 0) }    // los ojos recorren las líneas por encima del libro
            }
        case .chase:
            if d > 45 { goal = CGPoint(x: m.x, y: m.y - 7 * U); speed = min(220, 70 + d) }
        case .scared:
            if d > 1 { goal = CGPoint(x: center.x - dx / d * 250, y: center.y - dy / d * 250) }
            speed = 380
        case .watch:
            // Se va a la esquina inferior derecha y se sienta a mirar la pantalla
            let a = area()
            let spot = CGPoint(x: a.maxX - W, y: a.minY)
            if hypot(spot.x - center.x, spot.y - center.y) > 3 { goal = spot; speed = 90 }
            else { sitting = true; look = (-1, 1) }
        case .clean:
            // Barre (pinta, carga la caja…) de un lado a otro mientras va moviendo los archivos uno por uno.
            // Con la laptop se sienta. Si escribes o presentas, trabaja en su lugar: la pose se ve, pero no cruza la pantalla.
            if tool == .laptop {
                sitting = true; look = (Int(now * 3) % 3 - 1, 0)
            } else if presenting || typing {
                look = (Int(sweepDir), -1)
            } else {
                let a = area()
                let tx = min(max(tidyOrigin.x + sweepDir * 70, a.minX + W / 2), a.maxX - W / 2)
                if abs(tx - center.x) < 3 { sweepDir = -sweepDir }
                goal = CGPoint(x: tx, y: tidyOrigin.y); speed = 55
                look = (Int(sweepDir), -1)
            }
            if !workQueue.isEmpty && now > nextTidyStep {
                workQueue.removeFirst()()
                nextTidyStep = now + tidyInterval
            }
            if workQueue.isEmpty && now > tidyUntil {
                let finish = onWorkFinished
                onWorkFinished = nil
                finish?(now)
            }
        default: break
        }
        // Travesura en curso: ella decide hacia dónde va
        if prank != nil && mood != .held { (goal, speed) = prankStep(now, dt: dt) }
        // Mientras le preguntas algo, se sienta donde está y "busca" en su laptop
        if thinking && mood != .held && mood != .scared {
            goal = nil; sitting = true
            look = (Int(now * 3) % 3 - 1, 0)
        }
        if camera && mood != .held { goal = nil }      // se queda quieto para la foto
        if djMode && mood != .held && mood != .clean && !thinking { goal = nil; sitting = true; djTick(now) }   // en su tornamesa
        if catching { goal = nil; sitting = false }    // se queda quieto con los brazos arriba para recibirlo
        if menuOpen { goal = nil }                     // quieto mientras eliges una opción del menú
        if chat.panel.isVisible && mood != .held { goal = nil }   // quieto mientras el chat está abierto (el globo sale de él)
        if camera && now - cameraStart > 0.9 && now - cameraStart < 1.0 { say("¡click!", 1.2) }
        walking = false
        if let g = goal {
            let gx = g.x - center.x, gy = g.y - center.y, gd = hypot(gx, gy)
            if gd > 1 {
                let s = min(speed * dt, gd)
                center.x += gx / gd * s; center.y += gy / gd * s
                walking = true
            }
        }
        if mood != .held { clamp() }

        hop += hopV; hopV -= 0.5
        if hop <= 0 { hop = 0; hopV = 0 }

        // Globos
        if dictation.listening { say("🎙️ te escucho", 1) }
        else if thinking { say("🔍" + String(repeating: ".", count: Int(now * 3) % 3 + 1), 1) }
        else if napping { say(Int(now) % 2 == 0 ? "z" : "zZ", 1) }
        else if bubble == nil && now > nextChatter {
            if media == .music { say(Bool.random() ? "♪" : "♫", 1.2); nextChatter = now + 3 }
            else if media == .video && sitting { say("🍿", 2); nextChatter = now + 12 }
            else if onPhone && sitting {
                say(["jaja", "👀", "😮", "lol", "♥"].randomElement()!, 1.2)
                nextChatter = now + .random(in: 8...16)
            }
            else if reading && sitting {
                say(["hmm", "📖", "ooh", "!"].randomElement()!, 1.2)
                nextChatter = now + .random(in: 10...18)
            }
        }
        if bubble != nil && now > bubbleUntil { bubble = nil }

        win.setFrameOrigin(NSPoint(x: center.x - W / 2, y: center.y))
        updateBubble()
        // Los clics atraviesan la ventana salvo cuando el cursor está sobre el cuerpo
        let bodyRect = NSRect(x: center.x - W / 2, y: center.y, width: W, height: 12 * U)
        win.ignoresMouseEvents = mood != .held && !bodyRect.contains(m) && !(catching && win.frame.contains(m))
        needsDisplay = true
    }

    var onSleepChange: ((Bool) -> Void)?

    // Arrastrar cosas hacia él
    var catching = false                           // estás arrastrando archivos por la pantalla
    var pressCount = 0, wasPressed = false

    // Modo DJ
    var djMode = false
    var djTrack: Music.Track?
    var djNextPoll: CFTimeInterval = 0
    var djPolling = false
}
