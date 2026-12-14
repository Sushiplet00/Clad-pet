import Cocoa
import Network

// MARK: - Telaraña, aviso de WiFi y lápices (según TRAVESURAS-CLIMA.md, 2026-12-11)

// MARK: Telaraña
//
// Cuenta 45 min sin teclado ni mouse en todo el Mac (CGEventSource), no el tiempo sin tocar a Clad. No avanza con
// video ni presentando (estar quieto mirando algo no es "abandonarlo"). Se completa 3 min después. Sin interruptor:
// solo aparece cuando no estás, y al volver se la sacude, así que nunca interrumpe.

enum Web {
    static let start: Double = 45 * 60
    static let grow: Double = 180

    /// Segundos desde la última tecla, clic o movimiento del mouse en cualquier app
    static var macIdle: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
}

extension Pet {
    func updateWeb(_ now: CFTimeInterval) {
        let dt = webClockLast == 0 ? 0 : now - webClockLast
        webClockLast = now
        let idle = Web.macIdle
        if idle < 2 {
            if webLevel > 0.3 { say("¡uf!", 1.2); hopV = 5 }   // volviste: se sacude la tela
            webClock = 0
        } else if media != .video && !presenting {
            webClock += min(dt, 1)                       // pausado con video o presentando
        }
        webLevel = CGFloat(min(max((webClock - Web.start) / Web.grow, 0), 1))
    }
}

// MARK: WiFi
//
// NWPathMonitor no pide permisos. Si se pierde la red, espera 4 s (los cortes cortitos no cuentan) y deja un globo
// "sin internet" sobre la cabeza mientras dure. Solo ve "sin ruta de red": un WiFi conectado a un router sin internet
// no se detecta.

final class NetWatch {
    private let monitor = NWPathMonitor()
    private var downSince: Date?
    private(set) var down = false
    var onChange: ((Bool) -> Void)?
    /// Para quien no tiene a mano la mascota (Claude.run): ¿hay red ahora?
    private(set) static var offline = false

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async { self?.update(path.status == .satisfied) }
        }
        monitor.start(queue: DispatchQueue(label: "clad.red"))
    }

    private func update(_ ok: Bool) {
        if ok {
            downSince = nil
            NetWatch.offline = false
            if down { down = false; onChange?(false) }
            return
        }
        guard downSince == nil else { return }
        let mark = Date(); downSince = mark
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self = self, self.downSince == mark, !self.down else { return }
            self.down = true; NetWatch.offline = true; self.onChange?(true)
        }
    }
}

// MARK: Lápices
//
// Ajustes → Apariencia → Color → Otro color… abre el panel de colores de macOS en la pestaña de lápices
// (se fija cada vez, porque macOS recuerda la última pestaña). El color se aplica en vivo.

final class ColorPicker: NSObject {
    static let shared = ColorPicker()
    weak var pet: Pet?

    static func open(for pet: Pet) {
        shared.pet = pet
        let panel = NSColorPanel.shared
        panel.mode = .crayon
        panel.showsAlpha = false
        panel.color = PetLook.body
        panel.setTarget(shared)
        panel.setAction(#selector(changed(_:)))
        panel.isContinuous = true
        panel.title = "Color de Clad"
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc func changed(_ sender: NSColorPanel) {
        PetLook.setCustom(sender.color)
        pet?.needsDisplay = true
        pet?.onSleepChange?(pet?.sleepMode ?? false)      // la pill también
    }
}
