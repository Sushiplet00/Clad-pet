import Cocoa
import WebKit
import Darwin

// MARK: - Radio Claude FM (prueba medida)
//
// Claude FM es la transmisión lo-fi en vivo de Anthropic en YouTube. Se reproduce con el reproductor oficial de
// YouTube (IFrame API) en un mini reproductor de Clad (video de 200×200 + ficha), sin abrir el navegador.
//
// Reglas de esta prueba:
// - El reproductor se VE (mínimo 200×200, como piden las políticas de YouTube): no hay reproductor escondido.
//   Las políticas prohíben reproducir "desde un reproductor que no se muestra en la pantalla" (III.I.9) y separar
//   el audio del video (III.I.7). Por eso tampoco se saca la URL del stream para pasarla a AVPlayer.
// - El motor web existe solo mientras suena. Apagar = cerrar el panel = se destruye el WKWebView.
//   No hay "pausa": en un en vivo pausar y apagar es lo mismo, y así no queda un motor web ocupando memoria.
// - El panel mide su propio costo (memoria y CPU de los procesos web que son de Clad) cada 2 s.
//
// Para quitarlo: borrar este archivo y las dos líneas marcadas con "RADIO" (menú de Música y chat).
// Para apagarlo sin borrar nada: Radio.enabled = false.

final class Radio: NSObject, NSWindowDelegate, WKScriptMessageHandler {
    static let enabled = true
    static let shared = Radio()

    /// La transmisión cambia de dirección cuando la reinician; se puede cambiar con "radio <enlace>" en el chat
    static let defaultVideo = "tRsQsTMvPNg"
    static var videoID: String {
        get { UserDefaults.standard.string(forKey: "radioVideo").flatMap { validID($0) ? $0 : nil } ?? defaultVideo }
        set { UserDefaults.standard.set(newValue, forKey: "radioVideo") }
    }
    /// Origen con el que se presenta el reproductor ante YouTube (las políticas piden identificarse con el Referer)
    static let origin = "https://local.miniclaude"

    private(set) var panel: NSPanel?
    private var web: WKWebView?
    private var meterLabel: NSTextField?
    private var statusLabel: NSTextField?
    private var liveLabel: NSTextField?
    private var titleLabel: NSTextField?
    private weak var pet: Pet?
    private var timer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var meter = RadioMeter()
    private var report: ((String) -> Void)?

    var isOn: Bool { panel != nil }

    // MARK: Encender

    func start(pet: Pet, report: @escaping (String) -> Void) {
        guard Radio.enabled else { return }
        self.report = report
        guard !isOn else { panel?.orderFrontRegardless(); report("La radio ya está sonando 📻"); return }
        self.pet = pet

        // Una sola música a la vez: sale del modo DJ y pausa Música o Spotify si están sonando (no los cierra)
        if pet.djMode { pet.setDJ(false) }
        DispatchQueue.global(qos: .utility).async {
            for p in [Music.Player.music, .spotify] where Music.isRunning(p) && Music.now(p)?.playing == true {
                _ = Music.send(.pause, to: p)
            }
        }

        // Mini reproductor: el video en el mínimo que permite YouTube (200×200) y al lado la ficha con lo que suena.
        // No se tapa ni se esconde: las políticas cuentan tapar el reproductor igual que esconderlo (III.I.6, III.I.9).
        // Con un reproductor chico, YouTube elige solo una calidad baja: es la única forma de bajarla que permite
        // (setPlaybackQuality no hace nada desde 2019).
        let side: CGFloat = 200, cardW: CGFloat = 190, totalW = side + cardW
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: totalW, height: side),
                        styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = "📻 Claude FM"
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.delegate = self

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()            // sin cookies ni caché en disco
        config.mediaTypesRequiringUserActionForPlayback = []   // el panel ya está a la vista cuando empieza
        config.userContentController.add(WeakHandler(self), name: "radio")
        let w = WKWebView(frame: NSRect(x: 0, y: 0, width: side, height: side), configuration: config)

        let x = side + 10, cw = cardW - 18
        let live = NSTextField(labelWithString: "● CONECTANDO")
        live.font = .systemFont(ofSize: 10, weight: .bold)
        live.textColor = .secondaryLabelColor
        live.frame = NSRect(x: x, y: side - 24, width: cw, height: 14)
        let title = NSTextField(wrappingLabelWithString: "Claude FM")
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.maximumNumberOfLines = 3
        title.lineBreakMode = .byTruncatingTail
        title.frame = NSRect(x: x, y: side - 74, width: cw, height: 46)
        let status = NSTextField(labelWithString: "Claude en YouTube")
        status.font = .systemFont(ofSize: 10)
        status.textColor = .secondaryLabelColor
        status.frame = NSRect(x: x, y: side - 92, width: cw, height: 14)
        let m = NSTextField(wrappingLabelWithString: "Midiendo el costo…")
        m.font = .monospacedDigitSystemFont(ofSize: 9.5, weight: .regular)
        m.textColor = .secondaryLabelColor
        m.frame = NSRect(x: x, y: 40, width: cw, height: 54)
        let off = NSButton(title: "Apagar", target: self, action: #selector(offClicked))
        off.bezelStyle = .rounded
        off.frame = NSRect(x: x - 4, y: 8, width: cw + 8, height: 26)

        let content = NSView(frame: NSRect(x: 0, y: 0, width: totalW, height: side))
        for v in [w, live, title, status, m, off] as [NSView] { content.addSubview(v) }
        p.contentView = content
        p.setFrameOrigin(Radio.panelOrigin(for: p.frame.size, near: pet))

        panel = p; web = w; meterLabel = m; statusLabel = status; liveLabel = live; titleLabel = title
        p.orderFrontRegardless()          // primero se ve, después suena (las políticas no dejan autoplay sin ver el reproductor)
        w.loadHTMLString(Radio.html(video: Radio.videoID), baseURL: URL(string: Radio.origin + "/"))

        meter = RadioMeter()
        meter.sample(web: w)              // punto de partida para medir la CPU
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
        watch()
        pet.say("📻 Claude FM", 2)
        report("📻 Pongo Claude FM en un mini reproductor. Al lado del video ves qué suena y cuánta memoria y CPU gasta. Para apagarla: Apagar, la × o \"apaga la radio\".")
    }

    // MARK: Apagar (destruye el motor web)

    @objc private func offClicked() { stop() }
    func windowWillClose(_ notification: Notification) { stop(closing: true) }

    func stop(_ why: String? = nil, closing: Bool = false) {
        guard let p = panel else { return }
        let summary = meter.summary
        timer?.invalidate(); timer = nil
        unwatch()
        if let w = web {
            w.configuration.userContentController.removeScriptMessageHandler(forName: "radio")
            w.stopLoading()
            w.loadHTMLString("", baseURL: nil)
            w.removeFromSuperview()
        }
        web = nil; meterLabel = nil; statusLabel = nil; liveLabel = nil; titleLabel = nil; panel = nil
        p.delegate = nil
        if !closing { p.close() }
        p.contentView = nil

        let head = why ?? "Radio apagada 📻"
        report?(summary.isEmpty ? head : "\(head). En esta sesión: \(summary).")
        pet?.say("📻 fin", 1.5)
        // A los 5 s revisa si quedó algún proceso web de Clad vivo (no debería: así se comprueba que se liberó)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self = self, !self.isOn else { return }
            let left = RadioMeter.webProcesses().reduce(UInt64(0)) { $0 + (RadioMeter.usage($1)?.footprint ?? 0) }
            self.report?(left == 0 ? "Comprobado: el motor web se cerró entero, Clad volvió a su consumo normal."
                                    : "Ojo: 5 s después de apagar aún quedan \(RadioMeter.mb(left)) en procesos web de Clad.")
        }
    }

    // MARK: Medición cada 2 s

    private func tick() {
        guard let w = web else { return }
        if pet?.djMode == true { stop("Apagué la radio porque pusiste el modo DJ (usa Música)"); return }
        meter.sample(web: w)
        meterLabel?.stringValue = meter.line
    }

    // MARK: Lo que la corta sin que lo pidas

    private func watch() {
        let ws = NSWorkspace.shared.notificationCenter
        let dnc = DistributedNotificationCenter.default()
        func on(_ c: NotificationCenter, _ n: Notification.Name, _ why: String) {
            let o = c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.stop(why) }
            observers.append((c, o))
        }
        on(ws, NSWorkspace.willSleepNotification, "Apagué la radio porque el Mac se fue a dormir")
        on(ws, NSWorkspace.screensDidSleepNotification, "Apagué la radio porque se apagó la pantalla")
        on(dnc, Notification.Name("com.apple.screenIsLocked"), "Apagué la radio porque bloqueaste la pantalla")
    }

    private func unwatch() {
        for (c, o) in observers { c.removeObserver(o) }
        observers = []
    }

    // MARK: Lo que avisa el reproductor

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let kind = body["kind"] as? String else { return }
        let value = (body["value"] as? NSNumber)?.intValue ?? -99
        switch kind {
        case "state":
            let names = [-1: "● CARGANDO", 0: "■ TERMINÓ", 1: "● EN VIVO", 2: "❚❚ EN PAUSA", 3: "● CARGANDO", 5: "● LISTO"]
            liveLabel?.stringValue = names[value] ?? "…"
            liveLabel?.textColor = value == 1 ? .systemRed : .secondaryLabelColor
        case "title":
            if let t = body["value"] as? String, !t.isEmpty { titleLabel?.stringValue = t }
        case "quality":
            // Lo que YouTube eligió para este tamaño: sirve para comprobar que el video va en calidad baja
            let q = body["value"] as? String ?? ""
            let names = ["tiny": "144p", "small": "240p", "medium": "360p", "large": "480p", "hd720": "720p", "hd1080": "1080p"]
            statusLabel?.stringValue = "Claude en YouTube · video \(names[q] ?? q)"
        case "error":
            let why: String
            switch value {
            case 100: why = "La transmisión ya no está en esa dirección (pasa cuando la reinician). Copia el enlace nuevo de YouTube y escríbeme \"radio\" seguido del enlace."
            case 101, 150: why = "El canal ya no permite reproducir la transmisión fuera de YouTube. No hay rodeo permitido: ábrela en el navegador o probamos una radio con stream abierto."
            case 153: why = "YouTube rechazó el reproductor por no identificarse (error 153). Avísale a Claude Code: hay que revisar el origen del reproductor."
            default: why = "El reproductor de YouTube falló (error \(value))."
            }
            liveLabel?.stringValue = "✕ ERROR \(value)"
            liveLabel?.textColor = .systemRed
            report?(why)
            pet?.say("📻 ✕", 2)
        default: break
        }
    }

    // MARK: Piezas

    /// El reproductor oficial (IFrame API). Solo el id del video se inserta, y antes se valida (11 caracteres seguros).
    static func html(video: String) -> String {
        let id = validID(video) ? video : defaultVideo
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#p{width:100%;height:100%}</style>
        </head><body><div id="p"></div>
        <script>
        function post(k,v){try{window.webkit.messageHandlers.radio.postMessage({kind:k,value:(v===undefined?null:v)})}catch(e){}}
        function onYouTubeIframeAPIReady(){
          new YT.Player('p',{width:'100%',height:'100%',videoId:'\(id)',
            playerVars:{autoplay:1,playsinline:1,rel:0,controls:0,fs:0,disablekb:1,origin:'\(origin)'},
            events:{onReady:function(e){e.target.playVideo();post('ready')},
                    onStateChange:function(e){post('state',e.data);
                      if(e.data===1){try{post('title',e.target.getVideoData().title)}catch(x){}}},
                    onPlaybackQualityChange:function(e){post('quality',e.data)},
                    onError:function(e){post('error',e.data)}}});
        }
        </script>
        <script src="https://www.youtube.com/iframe_api"></script>
        </body></html>
        """
    }

    static func validID(_ s: String) -> Bool {
        s.count == 11 && s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    /// youtube.com/watch?v=ID, youtu.be/ID, youtube.com/live/ID o /embed/ID
    static func videoID(from text: String) -> String? {
        for word in text.split(whereSeparator: { $0 == " " || $0 == "\n" }) {
            guard let u = URLComponents(string: String(word)), let host = u.host?.lowercased(),
                  host.hasSuffix("youtube.com") || host == "youtu.be" else { continue }
            if let v = u.queryItems?.first(where: { $0.name == "v" })?.value, validID(v) { return v }
            if let last = u.path.split(separator: "/").last.map(String.init), validID(last) { return last }
        }
        return nil
    }

    /// Arriba de Clad; si no cabe, al lado
    static func panelOrigin(for size: NSSize, near pet: Pet) -> NSPoint {
        guard let f = pet.window?.frame, let vis = (pet.window?.screen ?? NSScreen.main)?.visibleFrame else { return .zero }
        var o = NSPoint(x: f.midX - size.width / 2, y: f.maxY + 6)
        if o.y + size.height > vis.maxY { o.y = f.minY; o.x = f.minX - size.width - 6; if o.x < vis.minX { o.x = f.maxX + 6 } }
        o.x = min(max(o.x, vis.minX + 4), vis.maxX - size.width - 4)
        o.y = min(max(o.y, vis.minY + 4), vis.maxY - size.height - 4)
        return o
    }

    // MARK: Menú y chat

    func menuItems(_ p: Pet) -> [RadialItem] {
        guard Radio.enabled else { return [] }
        if isOn {
            return [RadialItem(label: "Apagar radio", text: "FM", note: meter.short, on: true, action: { [weak self] in self?.stop() })]
        }
        return [RadialItem(label: "Radio Claude FM", text: "FM", note: "Lo-fi en vivo en un mini reproductor; mide su costo",
                           action: { [weak self, weak p] in
                               guard let self = self, let p = p else { return }
                               self.start(pet: p) { [weak p] in p?.report($0) }
                           })]
    }

    enum Request: Equatable { case on, off, link(String) }

    static func parse(_ q: String) -> Request? {
        guard enabled else { return nil }
        let f = FileSearch.fold(q).trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "¿?¡!.")))
        let radioWord = f.contains("radio") || f.contains("claude fm")
        // Con la radio sonando, "pausa" o "silencio" la apagan (antes de que lleguen a Música)
        if shared.isOn, Music.parse(q) == .command(.pause) { return .off }
        guard radioWord else { return nil }
        if f.hasPrefix("radio"), let id = videoID(from: q) { return .link(id) }
        let offWords = ["apaga", "quita", "para la", "deten", "cierra", "pausa", "silencia", "saca"]
        if offWords.contains(where: { f.contains($0) }) { return .off }
        let onWords = ["pon", "prende", "enciende", "activa", "abre", "quiero", "reproduce", "play"]
        if f == "radio" || f == "claude fm" || onWords.contains(where: { f.hasPrefix($0) || f.contains(" " + $0) }) { return .on }
        return nil
    }

    func handle(_ r: Request, pet: Pet, reply: @escaping (String) -> Void) {
        switch r {
        case .on: start(pet: pet, report: reply)
        case .off:
            if isOn { report = reply; stop() } else { reply("La radio no está sonando.") }
        case .link(let id):
            Radio.videoID = id
            reply("Listo, la radio ahora usa ese enlace de YouTube.")
            if isOn { report = reply; stop("Reinicio la radio con el enlace nuevo") }
            start(pet: pet, report: reply)
        }
    }
}

/// WKUserContentController retiene a su manejador: este intermediario evita que Radio quede atrapado en memoria
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(ucc, didReceive: message)
    }
}

// MARK: - Medidor: memoria y CPU de los procesos web de Clad
//
// WKWebView no corre dentro de Clad: macOS abre procesos aparte (WebContent, GPU, Networking) que se le atribuyen
// a Clad como "responsable". Se suman esos. La memoria es la "huella física" (la misma columna Memoria del
// Monitor de Actividad); la CPU es el % de un núcleo, como lo muestra el Monitor de Actividad.

struct RadioMeter {
    struct Usage { let footprint: UInt64; let cpuNanos: UInt64 }

    private var last: [pid_t: UInt64] = [:]
    private var lastTime: UInt64 = 0
    private(set) var memory: UInt64 = 0
    private(set) var cpu: Double = 0
    private(set) var procs = 0
    private var peakMemory: UInt64 = 0
    private var cpuSum: Double = 0
    private var samples = 0
    private var cladMemory: UInt64 = 0
    private var cladCPU: Double = 0
    private var cladLast: UInt64 = 0

    mutating func sample(web: WKWebView) {
        var pids = RadioMeter.webProcesses()
        if pids.isEmpty, let own = RadioMeter.webContentPID(web) { pids = [own] }   // sin la función de "responsable"
        let now = DispatchTime.now().uptimeNanoseconds
        let dt = lastTime == 0 ? 0 : Double(now - lastTime)
        var mem: UInt64 = 0, cpuNs: Double = 0, next: [pid_t: UInt64] = [:]
        for pid in pids {
            guard let u = RadioMeter.usage(pid) else { continue }
            mem += u.footprint
            if let prev = last[pid], u.cpuNanos >= prev { cpuNs += Double(u.cpuNanos - prev) }
            next[pid] = u.cpuNanos
        }
        if let me = RadioMeter.usage(getpid()) {
            cladMemory = me.footprint
            if dt > 0, cladLast > 0, me.cpuNanos >= cladLast { cladCPU = Double(me.cpuNanos - cladLast) / dt * 100 }
            cladLast = me.cpuNanos
        }
        last = next; procs = next.count; memory = mem
        if dt > 0 {
            cpu = cpuNs / dt * 100
            cpuSum += cpu; samples += 1
        }
        lastTime = now
        peakMemory = max(peakMemory, mem)
    }

    var average: Double { samples == 0 ? 0 : cpuSum / Double(samples) }

    var line: String {
        guard lastTime > 0, samples > 0 else { return "Midiendo el costo…" }
        return "Ahora: \(RadioMeter.mb(memory)) · \(Int(cpu.rounded())) % CPU\n"
            + "Prom. \(Int(average.rounded())) % · máx \(RadioMeter.mb(peakMemory))\n"
            + "Clad: \(RadioMeter.mb(cladMemory)) · \(Int(cladCPU.rounded())) %\n"
            + "\(procs) procesos web"
    }
    var short: String { samples == 0 ? "Midiendo…" : "\(RadioMeter.mb(memory)) · CPU \(Int(cpu.rounded())) %" }
    var summary: String {
        samples == 0 ? "" : "promedio \(Int(average.rounded())) % de CPU y hasta \(RadioMeter.mb(peakMemory)) de memoria en \(procs) procesos web"
    }

    static func mb(_ bytes: UInt64) -> String { "\(Int((Double(bytes) / 1_048_576).rounded())) MB" }

    // MARK: Lectura de procesos (libproc, sin permisos especiales: son procesos del mismo usuario)

    private typealias Responsible = @convention(c) (pid_t) -> pid_t
    private static let responsible: Responsible? = {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(sym, to: Responsible.self)
    }()

    /// Procesos com.apple.WebKit.* cuyo responsable es Clad
    static func webProcesses() -> [pid_t] {
        guard let resp = responsible else { return [] }
        let me = getpid()
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(n) + 64)
        let got = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard got > 0 else { return [] }
        var out: [pid_t] = []
        var name = [CChar](repeating: 0, count: 256)
        for pid in pids.prefix(Int(got)) where pid > 0 && pid != me {
            guard proc_name(pid, &name, UInt32(name.count)) > 0 else { continue }
            guard String(cString: name).hasPrefix("com.apple.WebKit"), resp(pid) == me else { continue }
            out.append(pid)
        }
        return out
    }

    /// Respaldo: el proceso WebContent de esta vista (propiedad privada; se pregunta antes de pedirla)
    static func webContentPID(_ web: WKWebView) -> pid_t? {
        let sel = NSSelectorFromString("_webProcessIdentifier")
        guard web.responds(to: sel), let n = web.value(forKey: "_webProcessIdentifier") as? NSNumber, n.int32Value > 0 else { return nil }
        return n.int32Value
    }

    private static let timebase: (UInt32, UInt32) = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return (tb.numer == 0 ? 1 : tb.numer, tb.denom == 0 ? 1 : tb.denom)
    }()

    static func usage(_ pid: pid_t) -> Usage? {
        var info = rusage_info_v4()
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        guard r == 0 else { return nil }
        // En Apple Silicon estos tiempos vienen en tics de mach_absolute_time, no en nanosegundos
        let ticks = info.ri_user_time + info.ri_system_time
        let ns = ticks * UInt64(timebase.0) / UInt64(timebase.1)
        return Usage(footprint: info.ri_phys_footprint, cpuNanos: ns)
    }
}
