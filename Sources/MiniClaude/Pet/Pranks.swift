import Cocoa

// MARK: - Travesuras: trote por detrás de las ventanas y paracaídas (según TRAVESURAS-CLIMA.md, 2026-12-11)
//
// Ajustes → Travesuras: sí/no. Son 4 al día (fijo), alternando trote y paracaídas, repartidas entre las 8 y las 22.
// A la hora que toca solo salen si estás en el Mac (actividad hace menos de 60 s), no escribiste en 20 s, no presentas,
// sin "No molestar", sin menú, chat, dictado, video ni telaraña. Si no, vuelve a mirar en 30 s. Cada una vale hasta la
// hora de la siguiente: si no hubo buen momento, ese día salen menos. Nunca se fuerzan.
//
// Trote: corre a la otra esquina. Si una ventana llega hasta el piso, Clad baja a nivel normal y se ordena debajo de
// ella (`order(.below, relativeTo:)`), así parece que pasa por detrás. Al salir vuelve a flotar encima.
// Paracaídas: busca una ventana con el borde de arriba alcanzable y un costado libre, camina hasta ella, trepa, se para
// arriba, salta y baja meciéndose con un paracaídas naranjo y blanco. Si le haces clic o lo agarras en el aire, abre el
// paracaídas y baja.

enum PrankPose { case none, trot, climb, parachute }

struct Prank {
    enum Kind { case trot, parachute }
    enum Phase { case trot, walk, climb, onTop, fall }
    var kind: Kind
    var phase: Phase
    var target = CGPoint.zero
    var window = NSRect.zero                     // la ventana a la que trepa (paracaídas)
    var side: CGFloat = 1                        // -1 trepa por la izquierda, 1 por la derecha
    var until: CFTimeInterval = 0
    var fallX: CGFloat = 0
    var behind: Int?                             // ventana bajo la que va (trote)
    var nextCheck: CFTimeInterval = 0
}

enum Pranks {
    /// Un solo interruptor (Ajustes → Travesuras). La cantidad es fija: son sorpresas, no algo que se dosifica.
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "travesurasOn") as? Bool
              ?? ((UserDefaults.standard.object(forKey: "travesuras") as? Int ?? 4) > 0) }   // respeta si antes elegiste 0
        set { UserDefaults.standard.set(newValue, forKey: "travesurasOn") }
    }
    static let perDay = 4

    /// Ventanas normales de otras apps, de adelante hacia atrás, con su número (para ordenarse debajo)
    static func windows(on screen: NSRect) -> [(rect: NSRect, number: Int)] {
        let me = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let topY = NSScreen.screens.first?.frame.maxY ?? 0
        return list.compactMap { w in
            guard (w[kCGWindowOwnerPID as String] as? Int32) != me, (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let n = w[kCGWindowNumber as String] as? Int,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bd as CFDictionary), r.width > 120, r.height > 90 else { return nil }
            let cocoa = NSRect(x: r.minX, y: topY - r.maxY, width: r.width, height: r.height).intersection(screen)
            return cocoa.isEmpty ? nil : (cocoa, n)
        }
    }

    /// Ventana para el paracaídas: borde de arriba alcanzable, un costado libre hasta el piso y nada tapando dónde se para.
    /// Devuelve la más cercana y por qué lado trepar.
    static func climbable(_ wins: [(rect: NSRect, number: Int)], area: NSRect, from x: CGFloat) -> (NSRect, CGFloat)? {
        var best: (NSRect, CGFloat, CGFloat)?
        for (i, w) in wins.enumerated() {
            let r = w.rect
            guard r.maxY < area.maxY - H - 10, r.maxY > area.minY + 140, r.width > 200 else { continue }
            let infront = wins[..<i].map { $0.rect }
            let others = wins.enumerated().filter { $0.offset != i }.map { $0.element.rect }
            for side: CGFloat in [-1, 1] {
                let sx = side < 0 ? r.minX - W * 0.32 : r.maxX + W * 0.32
                guard sx - W / 2 > area.minX, sx + W / 2 < area.maxX else { continue }
                let column = NSRect(x: sx - W / 2, y: area.minY, width: W, height: r.maxY - area.minY + 12 * U)
                let stand = NSRect(x: (side < 0 ? r.minX + 10 : r.maxX - 10 - W), y: r.maxY, width: W, height: 13 * U)
                if others.contains(where: { $0.intersects(column) }) || infront.contains(where: { $0.intersects(stand) }) { continue }
                let d = abs(sx - x)
                if best == nil || d < best!.2 { best = (r, side, d) }
            }
        }
        return best.map { ($0.0, $0.1) }
    }
}

extension Pet {
    var prankPose: PrankPose {
        guard let p = prank, mood != .held else { return .none }
        switch p.phase {
        case .trot: return .trot
        case .climb: return .climb
        case .fall: return .parachute
        default: return .none
        }
    }

    /// ¿Buen momento para una travesura?
    var prankMoment: Bool {
        let keyAge = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        return mood == .lounge && prank == nil && !sleepMode && !thinking && !djMode && !presenting && !menuOpen
            && !ContextSense.quiet && !chat.panel.isVisible && !dictation.listening && media != .video && webLevel == 0
            && keyAge > 20 && Web.macIdle < 60 && sense.visitSpot == nil
    }

    func startPrank(_ kind: Prank.Kind) {
        let a = area()
        if kind == .parachute,
           let (r, side) = Pranks.climbable(Pranks.windows(on: a), area: a, from: center.x) {
            var p = Prank(kind: .parachute, phase: .walk)
            p.window = r; p.side = side
            p.target = CGPoint(x: side < 0 ? r.minX - W * 0.32 : r.maxX + W * 0.32, y: a.minY)
            prank = p
            say("👀", 1.5)
            return
        }
        // trote (o paracaídas sin ventana a la que trepar)
        var p = Prank(kind: .trot, phase: .trot)
        p.target = CGPoint(x: center.x < a.midX ? a.maxX - W : a.minX + W, y: a.minY)
        prank = p
        say("¡a correr!", 1.2)
    }

    /// Un paso de la travesura: devuelve hacia dónde camina y a qué velocidad (nil = quieto o lo mueve ella misma)
    func prankStep(_ now: CFTimeInterval, dt: CGFloat) -> (CGPoint?, CGFloat) {
        guard var p = prank else { return (nil, 0) }
        defer { if prank != nil { prank = p } }
        let a = area()
        sitting = false
        func near(_ g: CGPoint) -> Bool { hypot(g.x - center.x, g.y - center.y) < 2 }

        switch p.phase {
        case .trot:
            if hop == 0 { hopV = 2.2 }                                   // trotecito
            look = (p.target.x > center.x ? 1 : -1, 0)
            // detrás de las ventanas que llegan al piso
            if now >= p.nextCheck {
                p.nextCheck = now + 0.15
                let floorWins = Pranks.windows(on: a).filter { $0.rect.minY <= a.minY + 4 }
                let under = floorWins.first { $0.rect.minX < center.x - W * 0.2 && $0.rect.maxX > center.x + W * 0.2 }
                if under?.number != p.behind {
                    p.behind = under?.number
                    if let n = under?.number { win.level = .normal; win.order(.below, relativeTo: n) }
                    else { win.level = .floating; win.orderFrontRegardless() }
                }
            }
            if near(p.target) {
                win.level = .floating; win.orderFrontRegardless()
                corner = p.target
                prank = nil; say("¡uf!", 1.2)
                enterLounge()
                return (nil, 0)
            }
            return (p.target, 175)
        case .walk:
            look = (p.target.x > center.x ? 1 : -1, 0)
            if near(p.target) { p.phase = .climb; say("¡arriba!", 1.2) }
            return (p.target, 85)
        case .climb:
            look = (Int(-p.side), 1)
            let top = CGPoint(x: p.target.x, y: p.window.maxY)
            if near(top) {
                p.phase = .onTop
                p.target = CGPoint(x: p.side < 0 ? p.window.minX + W * 0.5 + 4 : p.window.maxX - W * 0.5 - 4, y: p.window.maxY)
                p.until = now + 2.2
            }
            if now >= p.nextCheck { p.nextCheck = now + 1; if !windowStillThere(p.window) { startFall(&p) } }
            return (top, 38)
        case .onTop:
            look = (Int(p.side), -1)                                    // mira para abajo, hacia donde va a saltar
            if now >= p.nextCheck { p.nextCheck = now + 1; if !windowStillThere(p.window) { startFall(&p); return (nil, 0) } }
            if !near(p.target) { return (p.target, 50) }
            if now > p.until { say("¡ahí voy!", 1.5); hopV = 6; startFall(&p) }
            return (nil, 0)
        case .fall:
            // baja meciéndose; el viento lo corre un poco hacia afuera
            center.y -= 42 * dt
            p.fallX += p.side * 6 * dt
            center.x = p.fallX + CGFloat(sin(now * 2.2)) * 10
            if center.y <= a.minY {
                center.y = a.minY
                prank = nil; hopV = 4; say("¡aterricé!", 1.5)
                enterLounge()
            }
            return (nil, 0)
        }
    }

    private func startFall(_ p: inout Prank) {
        p.phase = .fall
        let edge = p.side < 0 ? p.window.minX - W * 0.6 : p.window.maxX + W * 0.6
        p.fallX = p.window.isEmpty ? center.x : edge
        if !p.window.isEmpty { center.x = edge }
    }

    private func windowStillThere(_ r: NSRect) -> Bool {
        Pranks.windows(on: area()).contains { abs($0.rect.minX - r.minX) < 6 && abs($0.rect.maxY - r.maxY) < 6 && abs($0.rect.width - r.width) < 6 }
    }

    /// Lo agarraste o le hiciste clic en el aire: abre el paracaídas y baja desde donde lo soltaste
    func prankReleased() {
        guard var p = prank else { return }
        win.level = .floating; win.orderFrontRegardless()
        if center.y > area().minY + 4 && (p.kind == .parachute || p.phase == .fall) {
            p.phase = .fall; p.window = .zero; p.fallX = center.x
            prank = p
            say("¡paracaídas!", 1.5)
        } else {
            prank = nil
        }
    }
}

// MARK: Horario

final class PrankClock {
    unowned let pet: Pet
    private var timer: Timer?
    private var day = ""
    private var done: Set<Int> = []
    private var nextKind: Prank.Kind = .trot

    init(pet: Pet) {
        self.pet = pet
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.check() }
    }

    /// Horas del día (decimales) en que toca cada una, repartidas entre las 8 y las 22
    static func slots(_ n: Int) -> [Double] { (0..<n).map { 8 + 14 * (Double($0) + 0.5) / Double(n) } }

    func check() {
        guard Pranks.enabled else { return }
        let n = Pranks.perDay
        let now = Date(), key = WeatherClock.dayKey(now)
        if key != day { day = key; done = [] }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let h = Double(c.hour!) + Double(c.minute!) / 60
        let s = PrankClock.slots(n)
        // la que toca: ya empezó y todavía no llega la siguiente
        guard let i = s.indices.last(where: { s[$0] <= h }), !done.contains(i),
              h < (i + 1 < s.count ? s[i + 1] : 22) else { return }
        guard pet.prankMoment else { return }                // no es buen momento: vuelve a mirar en 30 s
        done.insert(i)
        go()
    }

    /// Una ya (al encender Travesuras se hace una de muestra)
    func go() {
        pet.startPrank(nextKind)
        nextKind = nextKind == .trot ? .parachute : .trot
    }
}
