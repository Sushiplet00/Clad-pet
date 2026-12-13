import Cocoa

extension Pet {
    // MARK: Dibujo (pixel art en una grilla de U puntos; ver Support/Appearance.swift)
    //
    // Sprites según la hoja de sprites (2026-12-11). Grilla de 19 de ancho, el cuerpo centrado en la columna 9:
    //   cuerpo  x 5…13, y 3…11 (dormido, hasta y 10): cabeza y cintura del mismo ancho, ojos en x 7 y x 11, y 7…8
    //   banda   x 3…15, y 5…6: hombros (x 4 y x 14) y las manos en las puntas, recta, sin escalón (manos.diff, 2026-12-11)
    //   patas   x 7…8 y x 10…11: y 2 en tono oscuro, y 1 del color del cuerpo · sombra x 5…13, y 0
    //   Las manos van siempre a la misma altura, también al caminar (el paso lo marcan los pies).
    // Sentado se dibuja todo 2 filas más abajo y sin patas. Las coordenadas de los objetos son las de parado.
    //
    // Personajes (Pet/Character.swift): este archivo dibuja el cuerpo de Clad tal cual. Si elegiste otro personaje,
    // su cuerpo sale de las poses de su carpeta (rama else de abajo) y todo lo demás (objetos, gorro, audífonos, telaraña,
    // paracaídas, cartel) se dibuja igual encima. Si el personaje no tiene brazos ("objetos": "flotan"), no se dibujan
    // las manitos que tocan la laptop o la tornamesa y lo que se sostiene flota a su lado, subiendo y bajando.

    override func draw(_ dirty: NSRect) {
        NSColor.clear.set(); bounds.fill(using: .copy)
        NSGraphicsContext.current?.shouldAntialias = false
        let body = PetLook.body, legs = PetLook.legs, eyes = PetLook.eyes      // Ajustes → Apariencia → Color
        let lounging = mood == .lounge && !sleepMode && !thinking && !camera && !catching && !djMode
        let away = lounging && activity == .away
        let roping = lounging && activity == .rope && !sitting
        let ropeFrame = Int(t * 6) % 4                 // cuerda: arriba, adelante, salta, atrás (6 cuadros por segundo)
        let listening = (media == .music && mood == .lounge && sitting) || (djMode && !sleepMode && sitting && mood != .clean)
        let nod: CGFloat = listening && Int(t * 2.2) % 2 == 0 ? -U : 0     // cabecea al ritmo
        let jump: CGFloat = roping && ropeFrame == 2 ? 2 * U : 0           // salta cuando la cuerda pasa por abajo
        let b = (hop / U).rounded() * U - (sitting ? 2 * U : 0) + nod + jump
        let character = PetCharacter.current
        let floating = character.hold == .floating        // sin brazos: los objetos flotan a su lado
        var lift: CGFloat = 0                              // cuánto sube lo que flota (en pixeles de Clad)
        func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor? = nil) {
            (c ?? body).setFill(); NSRect(x: x * U, y: (y + lift) * U + b, width: w * U, height: h * U).fill()
        }
        /// Manitos que tocan un objeto (laptop, tornamesa): un personaje sin brazos no las tiene
        func hand(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { if !floating { px(x, y, w, h) } }
        func rgb(_ r: CGFloat, _ g: CGFloat, _ bl: CGFloat) -> NSColor { NSColor(srgbRed: r / 255, green: g / 255, blue: bl / 255, alpha: 1) }

        // Se fue: solo queda su cartel "VUELVO PRONTO" (si acercas el puntero, vuelve)
        if away {
            NSColor(white: 0, alpha: 0.16).setFill()
            NSRect(x: 6 * U, y: 0, width: 7 * U, height: U).fill()
            px(8, 0, 3, 6, rgb(140, 92, 51))                         // palo
            px(1, 6, 17, 10, ink)                                    // marco
            px(2, 7, 15, 8, rgb(250, 243, 222))
            px(2, 14, 15, 1, rgb(230, 218, 184))                     // sombra bajo el borde de arriba
            NSGraphicsContext.current?.shouldAntialias = true
            let font = NSFont.systemFont(ofSize: max(6, 2.3 * U), weight: .heavy)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            for (i, line) in ["VUELVO", "PRONTO"].enumerated() {
                let s = (line as NSString).size(withAttributes: attrs)
                let y = 11 * U - CGFloat(i) * s.height * 0.95 - s.height / 2 + U * 0.6
                (line as NSString).draw(at: NSPoint(x: (W - s.width) / 2, y: y), withAttributes: attrs)
            }
            return
        }

        let cam = camera && !sleepMode
        let asleep = napping || sleepMode
        let laptop = (thinking || (mood == .clean && tool == .laptop)) && sitting && !cam && !sleepMode
        let phone = onPhone && sitting && !laptop && !cam && !sleepMode
        let book = reading && sitting && !laptop && !cam && !sleepMode
        let deck = djMode && sitting && !laptop && !cam && !sleepMode && mood != .clean
        let cleaning = mood == .clean
        let sweeping = (cleaning && tool == .broom) || (lounging && activity == .sweep && !sitting)   // también barre por gusto
        let boxing = cleaning && (tool == .box || tool == .parcel)
        let headphones = (media == .music || deck) && mood != .held && mood != .scared && !sleepMode
        let pose = prankPose                           // travesuras: trote, trepar, paracaídas
        let phase = walking && !sitting ? Int(t * (pose == .trot ? 16 : 10)) % 2 : -1   // caminando: 0 = pie izq. arriba, 1 = pie der. arriba
        let blink = t.truncatingRemainder(dividingBy: 4) < 0.12
        // última fila de la cabeza (Clad dormido se achica una). Otro personaje no baja al sentarse: su pose "sentado"
        // ya está dibujada así, y el gorro y los audífonos tienen que seguir su cabeza.
        let headTop: CGFloat = character.builtIn ? (asleep ? 10 : 11) : character.headTop + (sitting ? 2 : 0)

        // sombra (no salta)
        NSColor(white: 0, alpha: 0.16).setFill()
        NSRect(x: 5 * U, y: 0, width: 9 * U, height: U).fill()

        // La pose que dibujó otro personaje (nil = Clad): si la dibujó con su objeto ("conObjeto"), no se pone el de Clad
        var drawnPose: PetPose? = nil
        func ownsProp(_ p: PetPose) -> Bool { drawnPose == p && character.ownProps.contains(p) }

        if character.builtIn {
            // patas (sentado no se ven): arriba en tono oscuro, el pie del color del cuerpo; la que se levanta pierde el pie
            if !sitting {
                for (i, x) in [CGFloat(7), 10].enumerated() {
                    if i == phase { px(x, 2, 2, 1) }                   // pie levantado: solo asoma el pie, una fila más arriba
                    else { px(x, 2, 2, 1, legs); px(x, 1, 2, 1) }
                }
            }

            // cuerpo
            px(5, 3, 9, headTop - 2)
            px(4, 5, 1, 2); px(14, 5, 1, 2)                   // hombros: solo la altura de la banda

            // brazos: las manos van adelante cuando sostiene algo (se dibujan con el objeto)
            if phone || book || laptop || cam || deck || boxing {
            } else if catching || pose == .parachute || pose == .climb {
                // "¡dámelo!" (y trepando o colgado del paracaídas): los dos brazos en V, unidos al hombro. Al agitarse
                // suben juntos y el tramo de adentro crece con la mano para que no se despegue.
                let w = CGFloat(pose == .parachute ? 0 : Int(t * 6) % 2)
                px(3, 6, 1, 3 + w); px(2, 8 + w, 1, 2)
                px(15, 6, 1, 3 + w); px(16, 8 + w, 1, 2)
            } else if cleaning && tool == .trash {
                px(3, 5, 1, 2); px(15, 5, 1, 2)
            } else if cleaning || sweeping {
                px(3, 5, 1, 2); px(15, 6, 1, 2)                     // el derecho sube 1 a sostener la escoba o el pincel
            } else if mood == .happy || mood == .scared || mood == .held {
                let armY: CGFloat = Int(t * 8) % 2 == 0 ? 6 : 5      // agita los brazos (6 como tope: más arriba se despegan)
                px(3, armY, 1, 2); px(15, armY, 1, 2)
            } else {
                px(3, 5, 1, 2); px(15, 5, 1, 2)
            }

            // ojos
            let ex = CGFloat(look.x), ey = CGFloat(look.y)
            if cam {
                // tapados por la cámara
            } else if asleep {
                px(6, 7, 2, 1, eyes); px(11, 7, 2, 1, eyes)
            } else if mood == .happy || listening {
                px(6, 7, 1, 1, eyes); px(7, 8, 1, 1, eyes); px(8, 7, 1, 1, eyes)
                px(10, 7, 1, 1, eyes); px(11, 8, 1, 1, eyes); px(12, 7, 1, 1, eyes)
            } else if mood == .scared || mood == .held {
                px(7, 6, 1, 3, eyes); px(11, 6, 1, 3, eyes)
                if mood == .scared { px(9, 4, 1, 1, eyes) }          // boquita de susto
            } else if blink {
                px(7, 7, 1, 1, eyes); px(11, 7, 1, 1, eyes)
            } else {
                px(7 + ex, 7 + ey, 1, 2, eyes); px(11 + ex, 7 + ey, 1, 2, eyes)
            }

        } else {
            // Otro personaje: la pose que le toca, o la más parecida que tenga (PetCharacter.resolve)
            var want: PetPose = .idle
            if cam { want = .camera }
            else if pose == .parachute { want = .parachute }
            else if pose == .climb { want = .climb }
            else if sleepMode { want = .sleep }
            else if asleep { want = .nap }
            else if laptop { want = .laptop }
            else if phone { want = .phone }
            else if book { want = .book }
            else if deck { want = .dj }
            else if catching { want = .catching }
            else if cleaning && tool == .brush { want = .brush }
            else if cleaning && tool == .trash { want = .trash }
            else if boxing { want = .box }
            else if sweeping { want = .sweep }
            else if roping { want = .rope }
            else if mood == .held { want = .held }
            else if mood == .scared { want = .scared }
            else if mood == .happy { want = .happy }
            else if listening { want = .music }
            else if hop > U / 2 { want = .hop }
            else if walking && !sitting { want = pose == .trot ? .trot : .walk }
            else if sitting { want = .sit }
            else if blink { want = .blink }
            drawnPose = character.resolve(want)
            if let f = character.frame(want, t: t) {
                let s = character.pixel                                       // 1, o 0,5 para dibujos con más detalle
                let x0 = ((19 - CGFloat(f.width) * s) / 2 / s).rounded(.down) * s   // centrado
                let y0: CGFloat = 1 + (sitting ? 2 : 0)                       // la última fila en los pies
                let flip = character.facesLeft && look.x > 0 && !cam    // dibujado mirando a la izquierda: se da vuelta hacia el puntero
                for y in 0..<f.height {
                    for x in 0..<f.width {
                        guard let k = f.at(flip ? f.width - 1 - x : x, y) else { continue }
                        let c: NSColor
                        switch k {
                        case .body: c = body
                        case .legs: c = legs
                        case .eyes: c = eyes
                        case .fixed(let fixed): c = fixed
                        }
                        px(x0 + CGFloat(x) * s, y0 + CGFloat(y) * s, s, s, c)
                    }
                }
            }
        }

        // gorro de pijama: borde blanco, cuerpo azul con rayas que se dobla hacia un lado, y pompón
        if sleepMode {
            let cap = rgb(94, 125, 203), stripe = rgb(156, 182, 246), trim = NSColor(white: 0.96, alpha: 1)
            px(5, headTop + 1, 9, 1, trim)
            px(6, headTop + 2, 7, 1, cap); px(8, headTop + 2, 1, 1, stripe); px(10, headTop + 2, 1, 1, stripe)
            px(8, headTop + 3, 8, 1, cap); px(10, headTop + 3, 1, 1, stripe); px(13, headTop + 3, 1, 1, stripe)
            px(11, headTop + 4, 4, 1, cap); px(13, headTop + 4, 1, 1, stripe)
            px(16, headTop + 3, 2, 2, trim)                         // pompón
        }

        // audífonos: cintillo sobre la cabeza, bajadas a los lados y almohadillas con brillo
        if headphones {
            let band = rgb(66, 66, 68), cup = rgb(105, 102, 121), shine = rgb(173, 173, 175)
            px(5, headTop + 1, 9, 1, band)
            px(4, headTop - 1, 1, 2, band); px(14, headTop - 1, 1, 2, band)
            px(3, 7, 2, 3, cup); px(14, 7, 2, 3, cup)
            px(3, 9, 1, 1, shine); px(15, 9, 1, 1, shine)
        }

        // paracaídas naranjo y blanco con sus cuerdas hasta las manos: cúpula con contorno y gajos de 3
        if pose == .parachute {
            let line = NSColor(white: 0.3, alpha: 0.85), white = NSColor(white: 0.97, alpha: 1)
            px(2, 10, 1, 6, line); px(16, 10, 1, 6, line); px(9, 12, 1, 4, line)
            let rows: [(CGFloat, CGFloat, CGFloat)] = [(20, 7, 12), (19, 5, 14), (18, 3, 16), (17, 2, 17)]
            px(7, 21, 5, 1, ink)
            for (y, x0, x1) in rows {
                px(x0 - 1, y, 1, 1, ink); px(x1, y, 1, 1, ink)
                if y == 20 { px(5, 21, 2, 1, ink); px(12, 21, 2, 1, ink) }
                if y == 19 { px(3, 20, 2, 1, ink); px(14, 20, 2, 1, ink) }
                if y == 18 { px(2, 19, 1, 1, ink); px(16, 19, 1, 1, ink) }
                var x = x0
                while x < x1 { px(x, y, 1, 1, Int((x - 2) / 3) % 2 == 0 ? orange : white); x += 1 }
            }
            px(1, 16, 17, 1, ink)                                   // borde de abajo
        }

        // Sin brazos, lo que se sostiene flota a su lado: sube y baja un pixel (el basurero y la tornamesa van en el suelo)
        let drift: CGFloat = floating ? CGFloat(Int(t * 2) % 2) + 1 : 0

        // celular visto desde atrás, con la cámara
        lift = drift
        if phone && !ownsProp(.phone) {
            px(8, 2, 3, 5, ink)
            px(9, 5, 1, 1, rgb(123, 121, 119))
        }

        // libro visto desde afuera: borde de las hojas, tapas, lomo y una hoja que se levanta al darla vuelta
        if book && !ownsProp(.book) {
            let blue = rgb(97, 112, 157), spine = rgb(64, 82, 123), back = rgb(146, 162, 201)
            let paper = rgb(250, 245, 228), gold = rgb(243, 203, 110)
            px(5, 6, 9, 1, paper)
            px(5, 2, 9, 4, blue)
            px(9, 2, 1, 4, spine)
            px(6, 3, 2, 2, back)                                  // texto de la contratapa
            px(11, 4, 2, 1, gold); px(11, 2, 2, 1, gold)          // título y pie de la portada
            let cycle = t.truncatingRemainder(dividingBy: 5)
            if cycle < 0.8 {                                      // cada 5 s da vuelta una hoja (tapa un ojo)
                let h = CGFloat(1 + Int(sin(cycle / 0.8 * .pi) * 2.5))
                px(10, 7, 2, h, paper); px(10, 7, 1, h, rgb(228, 222, 201))
            }
        }

        // laptop vista desde atrás: tapa plateada con logo, base y manitos tecleando
        if laptop && !ownsProp(.laptop) {
            px(6, 3, 7, 4, rgb(211, 209, 205))
            px(9, 4, 1, 2, .white)                                // logo
            px(5, 2, 9, 1, rgb(150, 148, 144))                    // base
            let k = Int(t * 9) % 2
            hand(5, k == 0 ? 3 : 4, 1, 1); hand(13, k == 1 ? 3 : 4, 1, 1)
        }

        lift = 0
        // tornamesa de DJ: mueble oscuro, disco girando, luces que parpadean y manitos haciendo scratch
        if deck && !phone && !book && !ownsProp(.dj) {
            let wood = NSColor(white: 0.20, alpha: 1), top = NSColor(white: 0.36, alpha: 1)
            px(1, 2, 17, 3, wood)
            px(1, 5, 17, 1, top)
            let spin = Int(t * 8) % 4
            px(3, 5, 6, 1, ink)
            px(4 + CGFloat(spin), 5, 1, 1, rgb(217, 64, 64))
            px(11, 5, 3, 1, NSColor(white: 0.8, alpha: 1))
            let beat = Int(t * 4) % 2 == 0
            px(11, 3, 1, 1, beat ? rgb(77, 230, 102) : top)
            px(13, 3, 1, 1, beat ? top : rgb(242, 191, 51))
            px(15, 3, 1, 1, rgb(217, 64, 64))
            px(3, 3, 5, 1, NSColor(white: 0.28, alpha: 1))
            let scratch = CGFloat(Int(t * 6) % 2)
            hand(2 + scratch * 2, 6, 2, 1); hand(14, 6, 2, 1)
        }

        lift = drift
        // cámara de fotos frente a la cara: sube, apunta y dispara el flash
        if cam && !ownsProp(.camera) {
            let e = t - cameraStart
            let lift: CGFloat = e < 0.25 ? -3 : (e > 1.9 ? -2 : 0)
            let dark = rgb(72, 72, 72), ring = rgb(157, 157, 157)
            let flash = e > 0.9 && e < 1.2
            px(6, 5 + lift, 7, 5, dark)                           // cuerpo
            px(7, 5 + lift, 5, 5, ring)                           // aro del lente
            px(7, 5 + lift, 1, 1, dark); px(11, 5 + lift, 1, 1, dark); px(7, 9 + lift, 1, 1, dark); px(11, 9 + lift, 1, 1, dark)
            px(8, 6 + lift, 3, 3, rgb(34, 34, 34))                // lente
            px(10, 8 + lift, 1, 1, rgb(222, 222, 222))            // brillo
            px(7, 10 + lift, 2, 1, flash ? .white : rgb(114, 116, 118))   // flash
            px(11, 10 + lift, 1, 1, rgb(227, 88, 65))             // botón
            if flash {
                let yellow = rgb(255, 238, 158)
                px(7, 13 + lift, 2, 1, yellow); px(5, 12 + lift, 1, 1, yellow); px(10, 12 + lift, 1, 1, yellow)
                NSColor(white: 1, alpha: 0.45).setFill(); bounds.fill(using: .sourceAtop)
            }
        }

        // cuerda para saltar: pasa por arriba, adelante, por debajo (y él salta) y por detrás
        if roping && !ownsProp(.rope) {
            let pink = rgb(240, 143, 157)
            switch ropeFrame {
            case 0: px(3, 7, 1, 7, pink); px(15, 7, 1, 7, pink); px(3, 13, 13, 1, pink)        // arriba de la cabeza
            case 1: px(3, 1, 1, 4, pink); px(15, 1, 1, 4, pink); px(3, 1, 13, 1, pink)         // adelante, a la altura de los pies
            case 2: px(3, -1, 1, 6, pink); px(15, -1, 1, 6, pink); px(3, -1, 13, 1, pink)      // por debajo: está en el aire
            default: px(2, 5, 1, 2, pink); px(16, 5, 1, 2, pink)                                // por detrás: solo asoman las puntas
            }
        }

        // escoba (ordenar o barrer por gusto): mango en diagonal desde la mano derecha, amarra roja y cerdas
        if sweeping && !ownsProp(.sweep) {
            let wood = rgb(158, 111, 66)
            let s = CGFloat(Int((sin(t * 12) * 1.2).rounded()))  // el cepillo va y viene
            px(16, 7, 1, 2, wood); px(15, 5, 1, 2, wood); px(14 + s, 3, 1, 2, wood)
            px(13 + s, 2, 2, 1, rgb(205, 72, 68)); px(15 + s, 2, 1, 1, rgb(196, 96, 93))
            px(13 + s, 1, 3, 1, rgb(229, 195, 110))
            px(13 + s, 0, 1, 1, rgb(189, 176, 150)); px(14 + s, 0, 1, 1, rgb(180, 141, 75)); px(15 + s, 0, 2, 1, rgb(228, 195, 107))
            for i in 0..<3 {                                      // polvito
                let ph = (t * 2 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let x = 12 + CGFloat(i) - sweepDir * CGFloat(Int(ph * 2.5))
                px(x, CGFloat(Int(ph * 3)), 1, 1, NSColor(white: 0.6, alpha: (1 - ph) * 0.7))
            }
        }

        // pincel pintando: sube y baja, con la punta del color de la carpeta y manchitas en el suelo
        if cleaning && tool == .brush && !ownsProp(.brush) {
            let sw = CGFloat(Int((sin(t * 10) * 1.2).rounded()))
            let wood = rgb(160, 111, 67)
            px(16, 7 + sw, 1, 2, wood); px(17, 6 + sw, 1, 1, wood)
            px(17, 5 + sw, 1, 1, rgb(192, 192, 192))              // virola metálica
            px(17, 3 + sw, 1, 2, paintColor)                      // punta con pintura
            for (i, x) in [CGFloat(9), 12, 14].enumerated() {      // manchas de pintura en el suelo
                let ph = (t * 1.5 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                px(x - sweepDir * CGFloat(Int(ph * 2)), 0, 2, 1, paintColor.withAlphaComponent(CGFloat(1 - ph) * 0.7))
            }
            if Int(t * 4) % 3 == 0 { px(17, 2 + sw, 1, 1, paintColor.withAlphaComponent(0.7)) }   // gota
        }

        lift = 0
        // basurero gris al lado: la tapa se abre y cae un papelito cada tanto
        if cleaning && tool == .trash && !ownsProp(.trash) {
            let bin = rgb(157, 157, 157), binDark = rgb(120, 120, 120)
            let open = Int(t * 3) % 2 == 0
            px(14, 0, 4, 4, bin)
            px(15, 1, 1, 2, binDark); px(17, 1, 1, 2, binDark)   // ranuras
            if open { px(17, 4, 1, 3, binDark) }                  // tapa levantada
            else { px(13, 4, 5, 1, binDark); px(15, 5, 2, 1, binDark) }
            let ph = (t * 1.6).truncatingRemainder(dividingBy: 1)
            if open { px(15, 4 + CGFloat(Int((1 - ph) * 2)), 1, 1, NSColor(white: 0.97, alpha: 1)) }
        }

        lift = drift
        // caja de cartón con una tarjeta SD pintada, cargada con los dos brazos
        if boxing && !ownsProp(.box) {
            let bob = CGFloat(Int(t * 6) % 2)
            px(5, 2 + bob, 9, 3, rgb(198, 150, 92))
            px(5, 5 + bob, 9, 1, rgb(158, 116, 64))               // tapas
            px(9, 5 + bob, 1, 1, rgb(224, 202, 156))              // cinta
            if tool == .box { px(11, 3 + bob, 1, 1, rgb(83, 97, 120)); px(11, 2 + bob, 2, 1, rgb(83, 97, 120)) }   // tarjetita SD (solo la de la SD)
        }

        lift = 0
        // tela de araña en la esquina de la cabeza; crece con el tiempo sin interacción
        if webLevel > 0 {
            let silk = NSColor(white: 0.93, alpha: 0.9)
            if webLevel < 0.5 {
                px(5, headTop, 3, 1, silk); px(5, headTop - 2, 1, 2, silk)
            } else {
                px(5, headTop, 6, 1, silk); px(5, headTop - 4, 1, 4, silk)          // bordes
                px(6, headTop - 3, 1, 1, silk); px(7, headTop - 2, 1, 1, silk); px(8, headTop - 1, 1, 1, silk)   // arco
                if webLevel >= 1 {                                // arañita colgando de su hilo, que sube y baja
                    let drop = CGFloat(Int(t) % 2)
                    px(9, headTop - 1, 1, 1, silk)
                    if drop > 0 { px(9, headTop - 2, 1, 1, silk) }
                    px(9, headTop - 2 - drop, 1, 1, rgb(34, 28, 24))
                }
            }
        }
    }
}
