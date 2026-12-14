import Cocoa

// MARK: - Cuántas veces por segundo se mueve y se dibuja Clad
//
// Antes era 60 veces por segundo siempre: también quieto en su esquina, en modo dormir, con la pantalla apagada
// o con la sesión bloqueada. Ahora va a 60 solo mientras algo se mueve (camina, salta, lo tomas, travesura,
// menú abierto, trabajando con archivos, el puntero cerca), a 15 quieto, a 5 en modo dormir y a 1 con la pantalla
// apagada, bloqueada o con otro usuario en el Mac. Lo que se mueve usa el tiempo real entre cuadros, así que
// camina a la misma velocidad aunque cambie el ritmo.

final class FrameClock {
    enum Pace: Double { case moving = 60, still = 15, asleep = 5, screenOff = 1 }

    unowned let pet: Pet
    private var timer: Timer?
    private(set) var pace: Pace?
    private var lastTick: CFTimeInterval = 0
    private var lastBusy: CFTimeInterval = 0
    /// Pantalla apagada, sesión bloqueada o con otro usuario: nadie lo está mirando
    private(set) var screenOff = false
    private var observers: [NSObjectProtocol] = []

    init(pet: Pet) {
        self.pet = pet
        let ws = NSWorkspace.shared.notificationCenter
        let dist = DistributedNotificationCenter.default()
        func watch(_ c: NotificationCenter, _ name: Notification.Name, off: Bool) {
            observers.append(c.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.setScreenOff(off) })
        }
        watch(ws, NSWorkspace.screensDidSleepNotification, off: true)
        watch(ws, NSWorkspace.screensDidWakeNotification, off: false)
        watch(ws, NSWorkspace.sessionDidResignActiveNotification, off: true)
        watch(ws, NSWorkspace.sessionDidBecomeActiveNotification, off: false)
        watch(dist, Notification.Name("com.apple.screenIsLocked"), off: true)
        watch(dist, Notification.Name("com.apple.screenIsUnlocked"), off: false)
    }

    func start() { set(.moving) }

    private func setScreenOff(_ off: Bool) {
        guard off != screenOff else { return }
        screenOff = off
        if !off { lastBusy = CACurrentMediaTime(); set(.moving) }      // al volver, que se vea fluido de inmediato
    }

    /// Segundos desde el cuadro anterior (con tope, para que no dé un salto después de una pausa larga)
    func step(_ now: CFTimeInterval) -> CGFloat {
        let d = lastTick == 0 ? 1.0 / 60 : now - lastTick
        lastTick = now
        return CGFloat(min(max(d, 1.0 / 120), 0.25))
    }

    /// Al final de cada cuadro: ¿se movió algo? Se queda rápido medio segundo más para que no tironee al partir o parar.
    func settle(_ now: CFTimeInterval, busy: Bool, asleep: Bool, working: Bool) {
        if busy { lastBusy = now }
        let want: Pace
        if screenOff { want = working ? .still : .screenOff }          // si está moviendo archivos, que termine
        else if now - lastBusy < 0.5 { want = .moving }
        else { want = asleep ? .asleep : .still }
        set(want)
    }

    private func set(_ p: Pace) {
        guard p != pace else { return }
        pace = p
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / p.rawValue, repeats: true) { [weak self] _ in self?.pet.tick() }
        // Con el ritmo lento macOS puede juntar los despertares con los de otras apps (ahorra batería)
        t.tolerance = p == .moving ? 0 : 0.2 / p.rawValue
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}
