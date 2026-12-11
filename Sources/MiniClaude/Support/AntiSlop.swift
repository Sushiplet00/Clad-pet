import Foundation

// MARK: - Filtro antislop para lo que Mini Claude redacta
// Sale del catálogo de la skill anti-slop (secciones 12 a 15: copy en inglés y en español de Chile,
// estructura, puntuación y microcopy). Dos capas:
//   1. `rules` va en el prompt para que Haiku no los escriba.
//   2. `scan` cuenta los tics de la respuesta; si no pasa el umbral, se pide UNA reescritura nombrándolos.
// Un tic que ya venía en el texto original del usuario no se cuenta: el texto del usuario manda.

enum AntiSlop {
    struct Hit: Equatable { let name: String; let strong: Bool; var found: [String] = [] }

    /// Umbral de la skill: pasa con 0 fuertes y como mucho 1 débil
    static func passes(_ hits: [Hit]) -> Bool { !hits.contains { $0.strong } && hits.count <= 1 }

    static let rules = """
    Escribe como habla una persona, no como un folleto ni como una IA. Evita estos tics:
    - Calcos motivacionales y verbos inflados: desbloquea, lleva al siguiente nivel, eleva, potencia, empodera; \
    en inglés unlock, elevate, empower, leverage, streamline. Usa el verbo concreto.
    - Adjetivos vacíos: integral, robusto, innovador, holístico, disruptivo, ecosistema, sinergia, de manera fluida, \
    sin complicaciones; en inglés seamless, robust, cutting-edge, game-changing, delve.
    - Muletillas: es importante destacar, cabe señalar, en este sentido, en el mundo actual, en definitiva, en resumen.
    - Verbos de oficina cuando hay uno simple: utilizar (usar), implementar, llevar a cabo (hacer), fomentar.
    - "No solo… sino también…", "No es X, es Y", "¿El resultado? …", "Imagina un mundo donde…".
    - Gerundio de remate (", garantizando…", ", asegurando…"): cierra la frase y empieza otra.
    - Raya suelta con espacios antes de un remate ( — ): usa coma, punto o dos puntos.
    - Mayúscula en cada palabra de un título: en español solo la primera y los nombres propios.
    - Tres adjetivos casi sinónimos seguidos, frases de una o dos palabras en serie ("Simple. Rápido.").
    - Negritas, etiquetas en negrita, emoji como viñetas y exceso de ¡!. ¡Ups! en errores.
    - "Espero que este correo te encuentre bien" y aperturas de relleno parecidas.
    Usa un solo registro (tú o usted) en todo el texto, el mismo del original o del pedido.
    Si el texto es en español, escríbelo en español de Chile: tú (salvo que el original o el pedido usen usted), pretérito simple (lo hicimos, no lo hemos hecho), \
    nunca vosotros ni palabras de España (vale, ordenador, móvil, coger). Sin voseo.
    """

    // (nombre, fuerte, patrones sobre el texto en minúsculas y sin tildes)
    private static let phrases: [(String, Bool, [String])] = [
        ("calco motivacional (desbloquea, siguiente nivel, eleva, potencia)", true,
         ["desbloquea", "al siguiente nivel", "a otro nivel", "eleva tu", "eleva la", "potencia tu", "potencia la", "empoderate", "empodera"]),
        ("adjetivo vacío (integral, robusto, innovador, sin complicaciones…)", true,
         ["integral", "robust", "innovador", "holistic", "disruptiv", "ecosistema", "sinergia", "de manera fluida",
          "de forma fluida", "sin complicaciones", "sin fisuras", "de vanguardia"]),
        ("\"no solo… sino también…\"", true, ["sino tambien"]),
        ("pregunta y revelación (¿El resultado? …)", true, ["¿el resultado?", "¿la clave?", "¿la respuesta?", "¿el secreto?", "the result?"]),
        ("voz de profesor (imagina un mundo donde…)", true, ["imagina un mundo", "sumerjamonos", "vamos a sumergirnos", "let's dive", "imagine a world"]),
        ("falso suspenso", true, ["y honestamente", "here's the thing", "here's the kicker"]),
        ("error con interjección (¡Ups!)", true, ["¡ups", "oops"]),
        ("apertura de relleno (espero que te encuentres bien…)", false,
         ["espero que este correo te encuentre", "espero que te encuentres muy bien", "espero que se encuentre muy bien",
          "i hope this email finds you"]),
        ("verbo de oficina (utilizar, implementar, llevar a cabo…)", false,
         ["utilizar", "utiliza ", "implementar", "llevar a cabo", "fomentar", "juega un papel"]),
        ("\"descubre\" como verbo de relleno", false, ["descubre "]),
    ]
    // Fuertes solo en conjunto: 2 o más del grupo cuentan como fuerte, 1 como débil
    private static let groups: [(String, [String])] = [
        ("muletillas de locutor (es importante destacar, en este sentido…)",
         ["es importante destacar", "es importante mencionar", "cabe senalar", "cabe destacar", "cabe mencionar",
          "en este sentido", "en el mundo actual", "en la actualidad", "en definitiva", "en resumen", "sin lugar a dudas"]),
        ("vocabulario LLM en inglés (delve, seamless, leverage…)",
         ["delve", "tapestry", "seamless", "leverage", "unlock", "elevate", "empower", "streamline", "cutting-edge",
          "game-changing", "in today's fast-paced", "testament to", "pivotal", "foster"]),
    ]

    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.anchorsMatchLines]) }
    private static let gerund = rx(#", (garantizando|asegurando|permitiendo|brindando|ofreciendo|logrando|contribuyendo|fomentando|potenciando|facilitando|ensuring|allowing|enabling)\b"#)
    private static let negParallel = rx(#"\bno es (un|una|solo|solamente) [^.,;\n]{1,40}, (es|sino) "#)
    private static let enNegParallel = rx(#"\b(it's|it is) not (a|an|just) [^.,;\n]{1,40}[,.] (it's|it is) "#)
    private static let emDashSpaced = rx(#"\S — \S|\S – \S|\S -- \S"#)
    private static let boldLabel = rx(#"^\s*([-*•]\s*)?\*\*[^*\n]{1,40}:?\*\*"#)
    private static let emojiBullet = rx(#"^\s*[\x{2705}\x{1F680}\x{2728}\x{1F4A1}\x{1F525}\x{1F3AF}\x{2B50}\x{26A1}\x{1F449}\x{2714}]"#)
    private static let staccato = rx(#"(^|[.!?] )\p{L}+\. \p{L}+\. \p{L}+\."#)

    private static func count(_ r: NSRegularExpression, _ s: String) -> Int { r.numberOfMatches(in: s, range: NSRange(s.startIndex..., in: s)) }

    /// Una línea corta tipo título con Mayúscula En Cada Palabra (solo cuenta palabras de 4+ letras)
    private static func titleCaseLines(_ s: String) -> Int {
        s.split(separator: "\n").filter { line in
            let words = line.split(separator: " ").map(String.init)
            // 4+ palabras, sin comas (las firmas "Saludos, Nombre Apellido" y los nombres sueltos no cuentan)
            guard words.count >= 4, words.count <= 12, !line.contains(","), !line.hasSuffix("."), line.count < 90 else { return false }
            let long = words.dropFirst().filter { $0.count >= 3 }
            return long.count >= 3 && long.allSatisfy { $0.first?.isUppercase == true }
        }.count
    }

    /// Todas las señales del texto, con su fuerza
    static func signals(_ text: String) -> [Hit] {
        let f = FileSearch.fold(text)
        var hits: [Hit] = []
        for (name, strong, pats) in phrases {
            let found = pats.filter { f.contains($0) }
            if !found.isEmpty { hits.append(Hit(name: name, strong: strong, found: found)) }
        }
        for (name, pats) in groups {
            let found = pats.filter { f.contains($0) }
            if !found.isEmpty { hits.append(Hit(name: name, strong: found.count >= 2, found: found)) }
        }
        if count(gerund, f) > 0 { hits.append(Hit(name: "gerundio de remate (\", garantizando…\")", strong: true)) }
        if count(negParallel, f) + count(enNegParallel, f) > 0 { hits.append(Hit(name: "paralelismo negativo (\"no es X, es Y\")", strong: true)) }
        if count(emDashSpaced, text) > 0 { hits.append(Hit(name: "raya a la inglesa con espacios ( — )", strong: true)) }
        if count(boldLabel, text) > 0 || text.contains("**") { hits.append(Hit(name: "negritas o etiquetas en negrita (**…**)", strong: true)) }
        if count(emojiBullet, text) > 0 { hits.append(Hit(name: "emoji como viñetas", strong: true)) }
        if count(staccato, text) > 0 { hits.append(Hit(name: "fragmentos staccato (\"Simple. Rápido. Seguro.\")", strong: true)) }
        if titleCaseLines(text) > 0 { hits.append(Hit(name: "Mayúscula En Cada Palabra en un título", strong: true)) }
        let bangs = text.filter { $0 == "!" }.count
        if bangs >= 3 { hits.append(Hit(name: "exceso de signos de exclamación", strong: false)) }
        return hits
    }

    /// Señales de la respuesta que no venían ya en el texto del usuario
    static func scan(_ output: String, original: String) -> [Hit] {
        let before = Set(signals(original).map(\.name))
        return signals(output).filter { !before.contains($0.name) }
    }

    static func retryPrompt(_ text: String, hits: [Hit]) -> String {
        """
        Este texto tiene tics de escritura de IA. Reescribe SOLO las partes que los tienen y deja todo lo demás igual: \
        mismo contenido, idioma, registro (tú o usted), saltos de línea y largo parecido. No agregues información.
        Tics que hay que sacar:
        \(hits.map { "- " + $0.name + ($0.found.isEmpty ? "" : ": " + $0.found.map { "«\($0.trimmingCharacters(in: .whitespaces))»" }.joined(separator: ", ")) }.joined(separator: "\n"))
        Si una frase de la lista no tiene reemplazo natural, bórrala. Quita también todo emoji al inicio de línea.

        <<<
        \(text)
        >>>
        """
    }
}
