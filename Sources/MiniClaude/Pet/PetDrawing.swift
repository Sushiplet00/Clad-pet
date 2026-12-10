import Cocoa

extension Pet {
    // MARK: Dibujo (todo en pixel art, sobre la misma grilla de U que el cuerpo)

    override func draw(_ dirty: NSRect) {
        NSColor.clear.set(); bounds.fill(using: .copy)
        NSGraphicsContext.current?.shouldAntialias = false
        let listening = (media == .music && mood == .lounge && sitting) || (djMode && !sleepMode && sitting && mood != .clean)
        let nod: CGFloat = listening && Int(t * 2.2) % 2 == 0 ? -U : 0     // cabecea al ritmo
        let b = (hop / U).rounded() * U - (sitting ? 2 * U : 0) + nod
        func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor = orange) {
            c.setFill(); NSRect(x: x * U, y: y * U + b, width: w * U, height: h * U).fill()
        }
        let cam = camera && !sleepMode
        let asleep = napping || sleepMode
        let laptop = thinking && sitting && !cam && !sleepMode
        let phone = onPhone && sitting && !laptop && !cam && !sleepMode
        let book = reading && sitting && !laptop && !cam && !sleepMode
        let deck = djMode && sitting && !laptop && !cam && !sleepMode && mood != .clean
        let cleaning = mood == .clean
        let headphones = (media == .music || deck) && mood != .held && mood != .scared && !sleepMode
        let top: CGFloat = asleep ? 10 : 11           // fila justo encima de la cabeza

        // sombra (no salta)
        NSColor(white: 0, alpha: 0.16).setFill()
        NSRect(x: 3 * U, y: 0, width: 10 * U, height: U).fill()

        // patas (sentado no se ven)
        if !sitting {
            let phase = walking ? Int(t * 10) % 2 : -1
            for (i, x) in [3, 5, 10, 12].enumerated() {
                let up: CGFloat = (i % 2 == phase) ? 1 : 0
                px(CGFloat(x), 1 + up, 1, 3 - up)
            }
        }

        // cuerpo y brazos
        px(2, 4, 12, asleep ? 6 : 7)
        if phone || book || laptop || cam || deck {
            // las manos van adelante, sosteniendo el objeto (se dibujan con él)
        } else if catching {
            let w = CGFloat(Int(t * 6) % 2)
            px(0, 10 + w, 2, 2); px(14, 11 - w, 2, 2)    // los dos brazos arriba: "¡dámelo!"
        } else if cleaning && tool == .trash {
            px(0, 6, 2, 2); px(14, 6, 2, 2)
        } else if cleaning {
            px(0, 6, 2, 2); px(14, 8, 2, 2)      // el brazo derecho sube a sostener la escoba
        } else {
            let armY: CGFloat = (mood == .happy || mood == .scared || mood == .held)
                ? 8 + CGFloat(Int(t * 8) % 2) : 6
            px(0, armY, 2, 2); px(14, armY, 2, 2)
        }

        // ojos
        let ex = CGFloat(look.x), ey = CGFloat(look.y)
        let blink = t.truncatingRemainder(dividingBy: 4) < 0.12
        if asleep {
            px(4, 6, 2, 1, ink); px(10, 6, 2, 1, ink)
        } else if mood == .happy || listening {
            px(4, 7, 1, 1, ink); px(5, 8, 1, 1, ink); px(6, 7, 1, 1, ink)
            px(9, 7, 1, 1, ink); px(10, 8, 1, 1, ink); px(11, 7, 1, 1, ink)
        } else if mood == .scared || mood == .held {
            px(5, 7, 1, 3, ink); px(10, 7, 1, 3, ink)
        } else if blink {
            px(5, 7, 1, 1, ink); px(10, 7, 1, 1, ink)
        } else {
            px(5 + ex, 7 + ey, 1, 2, ink); px(10 + ex, 7 + ey, 1, 2, ink)
        }

        // gorro de pijama: borde blanco, cuerpo azul con rayas que cae hacia un lado y pompón
        if sleepMode {
            let cap = NSColor(srgbRed: 0.30, green: 0.40, blue: 0.75, alpha: 1)
            let stripe = NSColor(srgbRed: 0.55, green: 0.65, blue: 0.95, alpha: 1)
            let trim = NSColor(white: 0.96, alpha: 1)
            px(3, top, 10, 1, trim)                       // borde
            px(4, top + 1, 8, 1, cap)
            px(6, top + 2, 7, 1, cap)
            px(9, top + 3, 5, 1, cap)
            px(13, top + 2, 2, 1, cap)                    // la punta se dobla hacia abajo
            px(6, top + 1, 1, 1, stripe); px(9, top + 1, 1, 1, stripe)
            px(8, top + 2, 1, 1, stripe); px(11, top + 2, 1, 1, stripe)
            px(11, top + 3, 1, 1, stripe)
            px(14, top, 2, 2, trim)                       // pompón
        }

        // audífonos: cintillo sobre la cabeza y almohadillas a los lados
        if headphones {
            let band = NSColor(white: 0.20, alpha: 1)
            let cup = NSColor(srgbRed: 0.33, green: 0.33, blue: 0.40, alpha: 1)
            let shine = NSColor(white: 0.62, alpha: 1)
            px(2, top, 12, 1, band)
            px(2, 10, 1, top - 9, band); px(13, 10, 1, top - 9, band)
            px(1, 7, 2, 3, cup); px(13, 7, 2, 3, cup)
            px(1, 9, 1, 1, shine); px(14, 9, 1, 1, shine)
        }

        // celular visto desde atrás: rectángulo negro con esquinas recortadas y cámara
        if phone {
            px(6, 2, 4, 5, ink)
            px(7, 5, 1, 1, NSColor(white: 0.40, alpha: 1))
            px(5, 3, 1, 2); px(10, 3, 1, 2)          // manitos
        }

        // libro visto desde afuera: tapas, lomo y una hoja que asoma al darla vuelta
        if book {
            let blue = NSColor(srgbRed: 0.30, green: 0.36, blue: 0.55, alpha: 1)
            let darkBlue = NSColor(srgbRed: 0.20, green: 0.24, blue: 0.40, alpha: 1)
            let paper = NSColor(srgbRed: 0.98, green: 0.95, blue: 0.86, alpha: 1)
            let gold = NSColor(srgbRed: 0.93, green: 0.76, blue: 0.36, alpha: 1)
            px(3, 6, 10, 1, paper)                   // borde de las hojas
            let cycle = t.truncatingRemainder(dividingBy: 5)
            if cycle < 0.8 {
                let p = cycle / 0.8                   // 0 → 1: la hoja cruza de derecha a izquierda
                let col = CGFloat(10 - Int(p * 7))
                let h = CGFloat(1 + Int(sin(p * .pi) * 2.5))
                px(col, 7, 2, h, paper)
                px(col, 7, 1, h, NSColor(srgbRed: 0.88, green: 0.84, blue: 0.74, alpha: 1))   // sombra de la hoja
            }
            px(3, 2, 4, 4, blue); px(9, 2, 4, 4, blue)
            px(7, 2, 2, 4, darkBlue)                  // lomo
            px(10, 4, 2, 1, gold); px(10, 2, 2, 1, gold)       // título y pie de la portada
            px(4, 3, 2, 2, NSColor(srgbRed: 0.50, green: 0.56, blue: 0.74, alpha: 1))   // texto de la contratapa
            px(2, 3, 1, 2); px(13, 3, 1, 2)          // manitos
        }

        // tornamesa de DJ: mueble oscuro, disco girando, luces que parpadean y manitos haciendo scratch
        if deck && !phone && !book {
            let wood = NSColor(white: 0.20, alpha: 1), top = NSColor(white: 0.36, alpha: 1)
            px(0, 2, 16, 3, wood)                                       // mueble (más arriba: sentado baja 2 filas)
            px(0, 5, 16, 1, top)                                        // cubierta
            let spin = Int(t * 8) % 4
            px(2, 5, 6, 1, ink)                                         // disco sobre la cubierta
            px(3 + CGFloat(spin), 5, 1, 1, NSColor(srgbRed: 0.85, green: 0.25, blue: 0.25, alpha: 1))   // etiqueta que gira
            px(10, 5, 3, 1, NSColor(white: 0.8, alpha: 1))              // brazo de la aguja
            let beat = Int(t * 4) % 2 == 0
            px(10, 3, 1, 1, beat ? NSColor(srgbRed: 0.3, green: 0.9, blue: 0.4, alpha: 1) : top)          // luces
            px(12, 3, 1, 1, beat ? top : NSColor(srgbRed: 0.95, green: 0.75, blue: 0.2, alpha: 1))
            px(14, 3, 1, 1, NSColor(srgbRed: 0.85, green: 0.25, blue: 0.25, alpha: 1))
            px(2, 3, 5, 1, NSColor(white: 0.28, alpha: 1))              // ranura del mixer
            let scratch = CGFloat(Int(t * 6) % 2)
            px(1 + scratch * 2, 6, 2, 1); px(13, 6, 2, 1)               // manitos: una hace scratch, otra en la consola
        }

        // laptop vista desde atrás: tapa plateada con logo, base y manitos tecleando
        if laptop {
            px(4, 2, 8, 5, NSColor(white: 0.78, alpha: 1))
            px(4, 2, 8, 1, NSColor(white: 0.62, alpha: 1))    // bisagra
            px(7, 4, 2, 2, NSColor(white: 0.95, alpha: 1))    // logo
            px(3, 1, 10, 1, NSColor(white: 0.35, alpha: 1))   // base
            let k = Int(t * 9) % 2
            px(3, k == 0 ? 3 : 2, 1, 2); px(12, k == 1 ? 3 : 2, 1, 2)
        }

        // cámara de fotos frente a la cara: sube, apunta y dispara el flash
        if cam {
            let e = t - cameraStart
            let lift: CGFloat = e < 0.25 ? -3 : (e > 1.9 ? -2 : 0)   // la sube al principio y la baja al final
            let dark = NSColor(white: 0.22, alpha: 1)
            px(4, 5 + lift, 8, 5, dark)                                   // cuerpo
            px(5, 10 + lift, 2, 1, NSColor(white: 0.38, alpha: 1))       // flash
            px(10, 10 + lift, 1, 1, NSColor(srgbRed: 0.85, green: 0.25, blue: 0.20, alpha: 1))   // botón
            px(6, 6 + lift, 4, 3, NSColor(white: 0.55, alpha: 1))        // aro del lente
            px(7, 5 + lift, 2, 5, NSColor(white: 0.55, alpha: 1))
            px(7, 6 + lift, 2, 3, NSColor(white: 0.10, alpha: 1))        // lente
            px(8, 8 + lift, 1, 1, NSColor(white: 0.85, alpha: 1))        // brillo del lente
            px(3, 6 + lift, 1, 2); px(12, 6 + lift, 1, 2)                 // manitos
            if e > 0.9 && e < 1.2 {                                       // ¡flash!
                let yellow = NSColor(srgbRed: 1.0, green: 0.93, blue: 0.55, alpha: 1)
                px(5, 10 + lift, 2, 1, .white)
                px(5, 11 + lift, 2, 1, yellow); px(4, 10 + lift, 1, 1, yellow); px(7, 10 + lift, 1, 1, yellow)
                px(3, 12 + lift, 1, 1, yellow); px(8, 12 + lift, 1, 1, yellow); px(5, 13 + lift, 2, 1, yellow)
                NSColor(white: 1, alpha: 0.45).setFill(); bounds.fill(using: .sourceAtop)
            }
        }

        // escoba barriendo, con polvo pixelado
        // pincel pintando: sube y baja, con la punta del color de la carpeta y manchitas en el suelo
        if cleaning && tool == .brush {
            let sw = CGFloat(Int((sin(t * 10) * 1.2).rounded()))
            let wood = NSColor(srgbRed: 0.55, green: 0.36, blue: 0.20, alpha: 1)
            px(14, 9 + sw, 1, 1, wood); px(14, 8 + sw, 1, 1, wood); px(15, 7 + sw, 1, 1, wood)
            px(15, 6 + sw, 1, 1, NSColor(white: 0.70, alpha: 1))       // virola metálica
            px(15, 4 + sw, 1, 2, paintColor)                            // punta con pintura
            for i in 0..<3 {                                            // manchas de pintura en el suelo
                let ph = (t * 1.5 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let x = CGFloat(13 - i * 2) - sweepDir * CGFloat(Int(ph * 2))
                px(x, 0, 2, 1, paintColor.withAlphaComponent(CGFloat(1 - ph) * 0.8))
            }
            if Int(t * 4) % 3 == 0 { px(15, 3 + sw, 1, 1, paintColor.withAlphaComponent(0.7)) }   // gota
        }

        // basurero gris al lado: la tapa se abre y cae un papelito cada tanto
        if cleaning && tool == .trash {
            let bin = NSColor(white: 0.55, alpha: 1), binDark = NSColor(white: 0.40, alpha: 1)
            let open = Int(t * 3) % 2 == 0
            px(12, 0, 4, 4, bin)
            px(13, 1, 1, 2, binDark); px(15, 1, 1, 2, binDark)     // ranuras
            if open { px(15, 4, 1, 3, binDark) }                    // tapa levantada
            else { px(11, 4, 6, 1, binDark); px(13, 5, 2, 1, binDark) }
            let ph = (t * 1.6).truncatingRemainder(dividingBy: 1)
            if open { px(13, 4 + CGFloat(Int((1 - ph) * 2)), 1, 1, NSColor(white: 0.97, alpha: 1)) }   // papelito cayendo
        }

        // caja de cartón con una tarjeta SD pintada, cargada con los dos brazos
        if cleaning && tool == .box {
            let bob = CGFloat(Int(t * 6) % 2)
            let card = NSColor(srgbRed: 0.72, green: 0.52, blue: 0.30, alpha: 1)
            let dark = NSColor(srgbRed: 0.55, green: 0.38, blue: 0.20, alpha: 1)
            px(3, 2 + bob, 10, 4, card)
            px(3, 5 + bob, 10, 1, dark)                   // tapas
            px(7, 5 + bob, 2, 1, NSColor(srgbRed: 0.85, green: 0.75, blue: 0.55, alpha: 1))   // cinta
            px(10, 2 + bob, 2, 2, NSColor(srgbRed: 0.25, green: 0.30, blue: 0.40, alpha: 1))  // etiqueta: una tarjetita SD
            px(11, 3 + bob, 1, 1, card)                   // con su esquina cortada
            px(2, 3 + bob, 1, 2); px(13, 3 + bob, 1, 2)   // manitos sosteniéndola
        }

        if cleaning && tool == .broom {
            let swing = Int((sin(t * 12) * 1.2).rounded())
            let fx = 12 + swing
            let wood = NSColor(srgbRed: 0.55, green: 0.36, blue: 0.20, alpha: 1)
            for i in 0..<8 {                            // mango en escalera, de la mano al cepillo
                let x = 14 + Int((Double(fx - 14) * Double(i) / 7).rounded())
                px(CGFloat(x), CGFloat(10 - i), 1, 1, wood)
            }
            let tan = NSColor(srgbRed: 0.88, green: 0.72, blue: 0.36, alpha: 1)
            let darkTan = NSColor(srgbRed: 0.65, green: 0.48, blue: 0.22, alpha: 1)
            px(CGFloat(fx - 1), 2, 3, 1, NSColor(srgbRed: 0.75, green: 0.20, blue: 0.20, alpha: 1))   // amarra
            px(CGFloat(fx - 1), 1, 3, 1, tan)
            px(CGFloat(fx - 2), 0, 5, 1, tan)
            px(CGFloat(fx - 1), 0, 1, 1, darkTan); px(CGFloat(fx + 1), 0, 1, 1, darkTan)
            for i in 0..<3 {
                let ph = (t * 2 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let x = CGFloat(fx + (i - 1) * 2) - sweepDir * CGFloat(Int(ph * 2.5))
                px(x, CGFloat(Int(ph * 3)), 1, 1, NSColor(white: 0.6, alpha: (1 - ph) * 0.7))
            }
        }

        // tela de araña pixelada en la esquina de la cabeza; crece con el tiempo sin interacción
        if webLevel > 0 {
            let silk = NSColor(white: 1, alpha: 0.75)
            var cells: [(Int, Int)] = []            // (fila, columna) desde la esquina
            let reach = webLevel < 0.5 ? 2 : 4       // los hilos de los bordes crecen
            for i in 0...reach { cells.append((0, i)); cells.append((i, 0)) }
            if webLevel >= 0.5 { cells += [(1, 3), (2, 2), (3, 1)] }   // un arco cruzando la esquina
            if webLevel >= 1 { cells.append((0, 5)) }                  // de aquí cuelga la araña
            for (r, c) in cells { px(CGFloat(2 + c), top - 1 - CGFloat(r), 1, 1, silk) }
            if webLevel >= 1 {
                // arañita colgando de su hilo entre los ojos, que sube y baja
                let drop = Int(t) % 2
                if drop > 0 { px(7, top - 2, 1, 1, silk) }
                let sy = top - 2 - CGFloat(drop)
                px(7, sy, 2, 1, ink)
            }
        }

    }

}
