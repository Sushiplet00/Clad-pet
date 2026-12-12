# Estado actual (léelo primero)

- El proyecto vive en `~/MiniClaude` (no en `~/Proyectos/MiniClaude`).
- **Repositorio:** `github.com/Sushiplet00/Clad-pet` (privado, rama `main`). Sirve para que cada chat parta del estado actual: después de cada commit, subirlo. Git en la terminal no tiene credenciales; el push se hace con GitHub Desktop ("Push origin"). Este archivo es el resumen que lee el próximo chat: mantenerlo al día.
- **No existe una "v2" todavía.** El código es el Mini Claude original, ya dividido en `Sources/MiniClaude/` (paso 1 hecho). No hay `Router`, `Intent` ni `Store` todavía: cada acción reconoce su pedido por palabras clave en `ChatWindow.send()` y guarda su propio registro de deshacer. Sonnet se usa solo para textos largos (paso 2) y el modo sin IA es el interruptor del menú.
- Ya está empaquetado como app (parte del paso 5): `./build-app.sh` compila todo `Sources/`, arma el ícono, firma ad-hoc e instala `/Applications/MiniClaude.app` (bundle id `local.miniclaude`, `LSUIElement`). Tiene "Abrir al iniciar sesión" con `SMAppService`.
- Los registros de deshacer ya están en `~/Library/Application Support/MiniClaude/`.
- **Paso 2 hecho** (redacción y corrección; la traducción se quitó a pedido del usuario): `Actions/Writing.swift` reconoce el pedido y arma el prompt; `Chat/Claude.swift` es la llamada suelta (`--no-session-persistence`, sin herramientas) que pide la regla 4. Textos de más de 4.000 caracteres van a Sonnet. Sin IA solo funciona "corrige", con `NSSpellChecker`.
- **Paso 3 hecho:** `Actions/Organize.swift` (por proyecto con IA: Haiku solo ve nombres y devuelve JSON que Swift valida; sin IA: por prefijo del nombre o por mes; plan + "sí" + pila de deshacer en `organizar.json`, se puede deshacer varias veces) y `Actions/Unused.swift` (`kMDItemLastUsedDate` > 90 días, ventana con casillas sin marcar de entrada, siempre a la papelera; con IA agrega una frase por archivo). "Ordenar escritorio" por tipo no cambió. "Por app de origen" quedó fuera.
- **Paso 4 hecho:** `Actions/ContentSearch.swift`. Solo responde a frases que hablan del contenido ("donde hablaba de", "que dice", "busca dentro"…); "busca X" por nombre no cambió. Con IA, Haiku recibe solo la pregunta y devuelve palabras clave + tipo en JSON (se limpian a letras/números antes de ir a Spotlight). `mdfind -onlyin ~` con `kMDItemTextContent`/nombre: primero todas las palabras, luego alguna, y si el tipo pedido no tiene resultados, cualquier tipo. Tope de 15 s y 15 resultados.
- **Paso 6 hecho:** `Actions/NotesSearch.swift`, solo lectura. JXA por `osascript` con las palabras como argumentos (nunca pegadas en el script); salta notas bloqueadas y eliminadas; tope 60 s. Con IA: Haiku saca palabras de la pregunta y después responde en una llamada aparte con máximo 8 notas recortadas (regla 4: las notas son datos). Sin IA: lista con fragmento. Clic en una nota → `miniclaude-note:<id>` la abre en Notas. Ojo: con firma ad-hoc, macOS puede volver a pedir el permiso de Automatización después de cada `build-app.sh`.
- **Paso 7 hecho:** `Actions/DaySummary.swift`, solo lectura. Mail por JXA (bandeja de entrada del período, tope 200, fragmento de 400 caracteres en los primeros 40; **si Mail está cerrado no lo abre**, porque el usuario podría usar Gmail en el navegador), Notas modificadas en el período (JXA), y Calendario + Recordatorios con EventKit (`requestFullAccessTo…`, claves `NSCalendars…`/`NSReminders…` en Info.plist; la guía los marcaba como propuesta, se incluyeron). Con IA: una llamada aparte con todo como datos (tope 24.000 caracteres). Sin IA: lista simple. "Resumen del día" = 1 día, "de la semana" = 7, "últimos N días" hasta 7.
- **Paso 8 hecho:** `Actions/MailOrganize.swift`. Bandeja de entrada de los últimos 7 días (tope 150). Haiku ve solo remitente, asunto, fecha y leído; devuelve `{"movimientos":[{"n","destino"}]}` y Swift acepta solo carpetas existentes de la misma cuenta, nunca Papelera/Spam/Enviados/Borradores/INBOX ni carpetas especiales de Gmail (salvo All Mail como archivo). Sin IA: carpeta con el nombre del remitente o dominio, y avisos automáticos ya leídos → archivo. **Nunca se archiva un correo sin leer**, ni con IA ni sin IA: `parseAI` descarta ARCHIVAR si el correo no está leído (Haiku lo hacía aunque el prompt lo prohibía; el usuario decidió esta regla). Plan + "sí"; el script de mover busca cada correo por `messageId` en su carpeta de origen justo antes (si ya no está, lo salta). Pila de deshacer en `correos.json`. Nunca borra ni marca como leído. Mail cerrado → no lo abre. **Probado contra Mail real** (cuenta iCloud, 2026-12-10): leer ~9 s para 25–29 correos, mover a Archive y deshacer de vuelta a INBOX funcionan y conservan el estado sin leer.
- **Paso 9 hecho (modo DJ):** `Actions/Music.swift`. Spotify y Música (Apple Music), detecta la que suena o está abierta; si no, la preferida (menú Música → App por defecto). Nunca le habla a una app cerrada salvo para reproducir. Controles: play/pausa/siguiente/anterior/volumen/qué suena. "Pon algo para…": en Música, Haiku elige entre tus playlists (solo nombres; se valida que exista; sin IA, por palabras del ánimo; si nada calza, biblioteca en aleatorio). En Spotify, AppleScript no permite buscar: se abre `spotify:search:` y el usuario elige. Mini Claude DJ: tornamesa pixelada + audífonos, revisa cada 4 s qué suena y comenta cada canción nueva (Haiku solo ve título y artista). Spotify no estaba instalado al implementarlo. **Al activar el modo DJ pone la "Estación de Chris"** (estación personal de Apple Music, `Music.stationURL`, id `ra.u-fe5904eff4d870a01abb70ff757aa95f`): AppleScript no ve las estaciones, pero abrir el enlace `music://` hace que Música la reproduzca, incluso cerrada. El submenú Música ya no tiene reproducir/pausar, siguiente, anterior ni volumen (a pedido); en el chat esos comandos siguen. Ojo: en AppleScript `st` es palabra reservada; `now()` la usaba y nunca funcionó hasta el 2026-12-10.
- **Filtro antislop en redacción:** `Support/AntiSlop.swift`, sacado de la skill anti-slop (secciones 12 a 15). Se aplica a redactar, formal, cercano y acortar; **no a "corrige"**, que respeta el estilo del usuario. Dos capas: `AntiSlop.rules` va en el system prompt (`Writing.system(for:)`), y `AntiSlop.scan` cuenta las señales de la respuesta, sin contar las que ya traía el texto original. Si no pasa el umbral (0 fuertes y como mucho 1 débil), se hace UNA reescritura que cita las frases exactas; se entrega la versión con menos puntaje y una nota con lo que quedó. Las reglas piden español de Chile. Antes del filtro, `Writing.stripMeta` quita un primer párrafo que presenta el texto (termina en ":" o dice "me falta un dato") y un último que ofrece ajustarlo, para que no lleguen al portapapeles; "Te dejo el informe adjunto." o "¿Quieres que lo veamos el lunes?" se quedan. Las pruebas del detector están en un `main.swift` de prueba (ver la última viñeta).
- **Contexto y 💡** (`Support/Context.swift`, portado de REACCIONES.md / el `MiniClaude.swift` del Escritorio, 2026-12-11). Sin grabación de pantalla: app al frente (solo bundle id), geometría de su ventana (CGWindowList, nunca títulos), portapapeles (solo cuándo y de qué tipo; ignora `org.nspasteboard.ConcealedType/TransientType` y lo que copió el propio Mini Claude vía `ContextSense.ownChange`), ritmo de tecleo (`CGEventSource.secondsSinceLastEventType`), Descargas nuevas y tarjetas con DCIM. Opcional "Leer lo que escribo" (Accesibilidad, solo Notas/TextEdit/Pages/Mail, nunca campos de contraseña, solo el párrafo del cursor). Presupuesto: gestos con enfriamiento; 💡 cada 20 min, 6 al día, dos ignorados del mismo tipo lo callan hasta mañana; ofrece en la pausa de 8 a 40 s tras ~90 s escribiendo; si vuelves a escribir se va. Clic en 💡 → revisar (corrector de macOS + Haiku en llamada aparte) y pregunta antes de copiar; Descargas con 30+ sueltos → ordenar por tipo con confirmación. `pet.presenting` (llamadas, Keynote/PowerPoint o pantalla completa que no sea de escritura ni video) solo lo calla, no lo esconde. "No molestar" y "Leer lo que escribo" en Ajustes del menú radial. `ChatWindow.confirm(_:cancel:_:)` es la pregunta genérica de sí/no. Ojo: con firma ad-hoc, macOS pierde el permiso de Accesibilidad en cada `build-app.sh`.
- **Dictar una nota** (`Actions/Dictation.swift`, portado del `MiniClaude.swift` del Escritorio, 2026-12-11). Burbuja Texto → Dictar una nota, o "dictar una nota" en el chat. `SFSpeechRecognizer` con `requiresOnDeviceRecognition = true`: si no hay modelo local, no dicta (nunca manda la voz a Apple). Prefiere es-CL (en este Mac hay modelo local para es-CL, es-419 y es-US); otra variante solo si el usuario acepta (se recuerda en `dictadoIdioma`). El audio va del micrófono al reconocedor en memoria, nunca a disco. Se detiene con Esc, el botón, un clic en Mini Claude o en la pill (que dice "Escuchando" en rojo), a los 45 s de silencio, a los 10 min, al dormir el Mac, bloquear la pantalla, cambiar el micrófono o mandarlo a dormir. La nota vive solo en la ventana hasta que la copias (solo en este Mac, sin Handoff) o la guardas; cerrar pregunta antes de perderla. Con IA: "Ordenar" y "Resumir" mandan el texto (no el audio) a Haiku; `dedupeSummary` saca las viñetas que Haiku repite en "Pendientes:". `Info.plist` lleva `NSMicrophoneUsageDescription` y `NSSpeechRecognitionUsageDescription` (sin ellas macOS cierra la app al pedir el permiso; `Dictation.possible` lo revisa). En macOS 27 `installTap` quedó obsoleto: se usa `__installTap(…error: ()…)` con `#available`. **No se probó dictando de verdad** (pide micrófono).
- **Calendario: añadir y organizar la semana** (`Actions/Agenda.swift`, 2026-12-11). Es lo único que **escribe** en el Calendario (antes era solo lectura; se cambió el texto del permiso en `build-app.sh`). Añadir rápido ("agrega al calendario: dentista el jueves a las 4"): Haiku devuelve `{"eventos":[…]}` con hora local; sin IA, `Agenda.localQuick` entiende hoy/mañana/pasado mañana, días de la semana, "el 17", "24 de diciembre", 17/12, "a las 4" (1 a 7 = tarde), 13:30, "de la tarde", "por 2 horas", "media hora". Organizar la semana ("organiza mi semana[: deseos]"): huecos libres de 7 días (L-V 9-19, S-D 10-14, 15 min de margen con tus eventos), Haiku reparte recordatorios y deseos en bloques y `Agenda.fit` descarta los que no caben enteros en un hueco o se pisan; sin IA, una tarea de 1 h por hueco, repartidas por día. Siempre plan → "sí" → se crean en el calendario por defecto con nota "Agregado por Mini Claude"; pila de 20 en `calendario.json`; deshacer borra solo eventos creados por Mini Claude cuyo título y hora no cambiaste. En el chat va antes del resumen ("organiza mi semana" contiene "mi semana"). **Guardar y deshacer no se probaron contra el Calendario real** (solo plan y validación con datos de prueba).
- **Paseo libre por el espacio sin ventanas** (2026-12-11, `Pet.checkDesktopFree` / `roam` en `Pet/Pet.swift`). Cada 2 s lee las ventanas normales de otras apps en su pantalla (`FrontApp.otherWindows(on:)`: CGWindowList, solo geometría, sin permisos; ignora las de menos de 120×90 y las transparentes). Si al menos 8 % de la pantalla está libre (grilla de 16×16), camina a lugares libres al azar (lejos, a velocidad variable, mirando hacia donde va) por un camino recto que no cruza ninguna ventana (`pathIsFree` revisa la franja entre puntos, no solo los puntos: en diagonal se colaba por las esquinas), y en cada parada hace algo distinto a la anterior: celular, libro, mirar alrededor (`Activity.look`), saltitos (`Activity.play`) o siesta si llevas 30 s sin mover el mouse. Si le ponen una ventana encima o tapan su destino, se corre. Con casi nada libre vuelve a su esquina de abajo como antes. No pasea con "No molestar", presentando, en modo DJ ni con video.
- **Nombre visible: Clad** (2026-12-11). Todo lo que se ve dice Clad (chat, globos, avisos, prompts, pill, `CFBundleName`/`CFBundleDisplayName`). **Por dentro sigue siendo MiniClaude** a propósito: la app `/Applications/MiniClaude.app`, el binario, el bundle id `local.miniclaude`, la carpeta `~/Library/Application Support/MiniClaude/` y el esquema `miniclaude-note:`; cambiarlos haría perder permisos, "Abrir al iniciar sesión" y el historial de deshacer. Los comentarios del código y este archivo siguen diciendo "Mini Claude".
- **Sprites y apariencia** (2026-12-11, según la hoja de sprites de Chris). `Pet/PetDrawing.swift` reescrito con la forma nueva en una grilla de **19 de ancho** (impar para que el cuerpo de 9/11 quede centrado; antes 16): cuerpo recto x5…13 y3…11 y banda de brazos x3…15 y5…6 sin escalón de hombro (desde `manos.diff` y la segunda hoja de Chris: manos siempre a la misma altura, también al caminar; el pie levantado solo asoma en y2; "¡dámelo!", trepar y paracaídas con los brazos en V x3 y6…8 + x2 y8…9; escoba/pincel suben el derecho a y6; feliz/susto agitan entre y5 y y6), dos patas x7…8 y x10…11 (y2 oscuro, y1 color del cuerpo), ojos x7 y x11. Sentado = 2 filas más abajo sin patas. El modo dormir ahora es de pie con gorro (como en la hoja). Telaraña: a la hora sin interacción, completa 3 min después (antes 2 y 5 min). Las medidas salieron de la imagen con un script que muestrea la grilla (7,5 px por pixel). **Ajustes → Apariencia** (`Support/Appearance.swift`): Color (7 paletas; Neutro por defecto; patas 18 % más oscuras; azul marino y negro con ojos claros; también tiñe la pill), Tamaño (Chico/Normal/Grande = U 2,5/3,5/4,5; `U`, `W`, `H` ahora son variables globales calculadas y `Pet.applySize()` cambia la ventana en vivo) y Reacciona al puntero (35/90/150/250 pt; reemplaza `reactRadius`). **Actividades nuevas** en su esquina y al pasear: barrer de pie (`Activity.sweep`, la misma escoba de ordenar), saltar la cuerda (`.rope`, 4 cuadros a 6/s: arriba, adelante, salta, atrás) y el cartel "VUELVO PRONTO" (`.away`, solo en la esquina; si acercas el puntero vuelve). `Pet.startCalm` elige: la siesta por mouse quieto ya no interrumpe, sale con 22 % al cambiar de actividad (antes se imponía a los 45 s y casi solo se veían celular, libro y siesta). Con música no barre, no salta ni se va.
- **Globos pixel** (2026-12-11, maqueta "Globos pixel" de Chris). Una sola pieza: `UI/PixelBalloon.swift` arma la forma como máscara en una grilla de 2 pt (borde de un pixel, esquinas en escalera, sombra abajo en el color del cuerpo, cola en escalera o, para la nube, dos burbujitas). Modo oscuro: relleno café oscuro y borde claro. La usan los avisos sobre la cabeza (`UI/Bubble.swift`; "■ sin internet" pinta el cuadrado rojo) y el chat (`UI/ChatBalloon.swift`): `ChatPanel` sin marco (Esc o × cierra), anclado sobre la cabeza y siguiendo a Clad (`ChatWindow.follow` desde `updateBubble`; con el chat abierto el globo chico se esconde). Lo tuyo arriba a la derecha en fichita gris, lo suyo debajo sin encabezado, campo dentro tras línea punteada, crece hasta ~12 líneas y después desplaza (solo baja al final cuando llega texto nuevo, `laidOutLength`; `follow` solo corre el panel). Con el chat abierto Clad no camina (`goal = nil` en `tick`) y el anclaje no depende de si está sentado. Mientras piensa (`pet.thinking` con el campo apagado) pasa a nube con tu pregunta y tres puntitos. **Botones de la ficha**: los `pending…` tienen `didSet` → `refreshActions()` muestra "No" y el verbo ("Ordenar 20", "Mover 3 a la SD", "Limpiar", "Agregar"…), que escriben sí/no por `send()`; escribir sí o no sigue sirviendo. "Organizar" se muestra como ficha (`appendCard`: carpeta, total, filas con cantidad, "↶ Se puede deshacer"). Los textos ya no dicen "Responde sí o no".
- **Telaraña, WiFi, lápices, clima y travesuras** (2026-12-11, desde `~/Desktop/TRAVESURAS-CLIMA.md`; los `.diff` que menciona no estaban, se implementó desde la descripción). `Support/Extras.swift`: telaraña a los 45 min sin teclado ni mouse en todo el Mac (`Web.macIdle`), pausada con video o presentando, sin interruptor (desde 2026-12-12); `NetWatch` (NWPathMonitor, espera 4 s, globo "■ sin internet" mientras dure; no detecta router sin internet); `ColorPicker` abre `NSColorPanel` en `.crayon` cada vez y guarda `colorCladPropio` (paleta "propio", ojos claros si es oscuro). `Actions/Weather.swift`: Open-Meteo (geocoding + daily), sesión efímera sin caché, se guarda solo ciudad y coordenadas (`climaCiudad`); mañana 8 h (hoy, hasta 12:00), noche 21 h (mañana), horas fijas desde 2026-12-12; espera una pausa (sin teclear 20 s, en el Mac, sin presentar); no gasta el 💡 y sale con "No molestar". `Pet/Pranks.swift`: 4 al día fijo (`Pranks.perDay`), interruptor `travesurasOn`, entre 8 y 22 h, alternando; cada una vale hasta la siguiente; solo en buen momento (`prankMoment`). Trote: corre a la otra esquina y bajo ventanas que tocan el piso pasa a `.normal` + `order(.below, relativeTo:)` (**no probado en pantalla real**). Paracaídas: `Pranks.climbable` elige ventana con costado libre y nada encima, camina, trepa, se para, salta y baja meciéndose; clic o soltarlo en el aire → paracaídas. En el menú (2026-12-12, Chris: "si son aleatorios, ¿para qué personalizarlos?"): ya no hay burbuja "Por su cuenta". Ajustes → "Travesuras: sí/no" (al encender hace una de muestra); Mi día → Clima (sin ciudad la pide y lo dice; con ciudad: Ahora y Ciudad…, que también la quita). "Tamaño mínimo para la SD" pasó a Archivos → Tarjeta SD (con 10 burbujas Ajustes se encimaba en la esquina derecha; el máximo ahí es 9).
- **Clic derecho = menú radial** (`UI/RadialMenu.swift`, portado del diff `menu-radial.diff` hecho sobre el archivo único viejo): seis burbujas en arco (Archivos, Texto, Buscar y preguntar, Mi día, Música, Ajustes) y abanicos hacia afuera para lo de adentro. Las burbujas se arman en `buildItems()` con el estado del momento y llaman a las mismas funciones de `PetMenu.swift` (ya no son `@objc` con `NSMenuItem`, reciben parámetros). Dormir no está (vive en la pill). Cambios respecto del diff: devuelve el foco a la app anterior al cerrar si no se abrió una ventana propia, redibuja también la etiqueta, respeta "Reducir movimiento", y los abanicos usan separación fija entre burbujas y prueban radios hasta 285 (con 7 burbujas en una esquina se encimaban). VoiceOver no lo lee. Para probar posiciones sin abrirlo en pantalla: un `main.swift` de prueba que arma un `Pet`, llena `radial.area/petRect/petHub/levels` y lo dibuja con `cacheDisplay`.
- **Modelo y esfuerzo: Ajustes → Modelo** (2026-12-11). Botonera en arco Haiku · Bajo · Medio · Alto · Sonnet (`ModelPrefs` en `Support/Config.swift`, claves `modeloSonnet` y `esfuerzo`). Con Haiku (por defecto) se respeta la regla 4: los textos largos igual van a Sonnet; con Sonnet, todo va a Sonnet. El esfuerzo va como `--effort low|medium|high` en `Claude.run` y en el chat (por defecto medio). El título del chat lo muestra ("Mini Claude · Haiku · medio"). La botonera solo se activa con Claude Code.
- **IA gratis: Ajustes → IA** (`Chat/AI.swift`, 2026-12-11, según IA.md del Escritorio). Burbujas Sin IA · Claude · Apple · Ollama. **Solo opciones sin cobro extra**: Claude Code (suscripción), modelo de Apple (FoundationModels, gratis, local, pero se equivoca más; entrada recortada a 8.000 caracteres) y Ollama (local, pide elegir un modelo instalado). Las claves de API (Anthropic, OpenAI, Gemini…) y el Llavero se dejaron fuera a propósito: el objetivo es poder usar Clad sin pagar Claude Pro. Si nunca elegiste, toma la primera que funcione en ese orden. `Claude.run` despacha al elegido, así que todas las acciones funcionan con cualquiera; con Apple u Ollama el chat no tiene memoria. Si Claude Code falla por límite de uso, suscripción o sesión (`ChatWindow.claudeProblem`), explica qué pasó en una línea y, si hay una IA gratis lista, **pregunta** si cambiar (nunca cambia sola; una vez por apertura del chat). Ese aviso solo está en el chat; las demás acciones caen a su versión sin IA como siempre.
- **Sobre ti** (`Support/Profile.swift`, `perfil.json` en `supportDir`). Lo único que Mini Claude guarda sobre el usuario, y solo lo que escribe a propósito en la ventana (se abre sola una vez en el primer arranque; "Ahora no" cuenta, `profileAsked`). Nombre, respuestas cortas o con explicación y "Sobre ti" (máx. 240) van a Claude como una línea al system prompt **solo del chat** (no a correos, notas ni páginas). Carpetas frecuentes (hasta 5): `FileSearch` también busca ahí; nunca salen del Mac. Destinos por tipo al ordenar **el Escritorio** (no Descargas): si la carpeta ya no existe, vuelve al Escritorio. Deshacer solo borra carpetas vacías que estén junto a los archivos originales (las que creó el orden), nunca un destino elegido (el original se fiaba del nombre de la carpeta). "Borrar todo" elimina el archivo. Arreglo respecto del original: la ventana se cortaba porque medía el contentView en vez de la lista.
- **Pose según la acción** (2026-12-12). Ya casi todo tenía su pose: ordenar/organizar y caché = escoba, colores = pincel, SD = caja con tarjeta, arrastrar a la papelera y "Sugerir papelera" = basurero, todo lo que llama a la IA o lee (chat, redactar, buscar, notas, resumen, clima) = laptop, captura = cámara, música = audífonos. Cambios: correos = caja **sin** la tarjeta SD (`Tool.parcel`), calendario = sentado en la laptop (`Tool.laptop`, antes cargaba la caja de la SD). Si lo tomas mientras trabaja (`mood == .clean`), al soltarlo sigue (`grabbedWhileWorking`): antes la tarea quedaba a medias, sin "¡Listo!" ni registro de deshacer. Si escribes (`typing`) o presentas, trabaja en su lugar en vez de ir y venir. Sin pose: dictar (no hay micrófono dibujado) y deshacer (es instantáneo).
- **Estilo del menú y el chat: Pixel o Glass** (2026-12-12, Ajustes → Apariencia → Estilo; clave `temaClad`, valor `glass`, por defecto pixel; se llamó "Apple" hasta que Chris lo renombró). `Support/Theme.swift`: `UITheme` y `Glass`, el único lugar con `#available(macOS 26, *)`. Glass usa el vidrio del sistema, **no una imitación**: `NSGlassEffectView` (style `.regular`, `cornerRadius`, `tintColor`, `contentView`) y `NSGlassEffectContainerView` (`spacing` 0). Menú radial: `UI/GlassBubbles.swift` pone un vidrio por burbuja donde dice `RadialMenu.placements` y dibuja encima `RadialMenu.drawFace` (los mismos íconos pixel, en `labelColor`; la elegida va teñida con el acento #D85F4C); la etiqueta va en `LabelOverlay` sobre los vidrios; todo se crea al abrir y se quita al cerrar. Chat: `ChatBalloonView.applyTheme()` mete un vidrio del tamaño del globo (radio 20, sin cola, `tailSpace` 0) y las piezas pasan a `balloon.host` (adentro del vidrio); `GlassChatFace` dibuja la línea y la nube de "pensando"; `PixelButton` se dibuja como cápsula. **Íconos en Glass:** cada `RadialItem` puede llevar `symbol` (SF Symbol, se dibuja como máscara en `labelColor`, en caché en `RadialMenu.symbolImage`); sin `symbol`, o si el nombre no existe, queda el ícono pixel o el texto. Los Clad en miniatura (Apariencia, Color) siguen pixel a propósito: son el personaje. **Marca de "abre una ventana"** (`opensWindow`, en los dos estilos, `RadialMenu.drawWindowBadge`): cuadrito abajo a la derecha de la burbuja; solo para ventanas o diálogos aparte (Lo último que hice, Reglas y carpetas, Sugerir papelera, Otro tamaño…, Dictar, Clima sin ciudad, Ciudad…, Sobre ti, Otro color…), no para lo que responde en el chat. **Siempre pixel en los dos estilos:** Clad, sus sprites, los globos chicos sobre la cabeza (`Bubble.swift`) y el color que elige Chris. Antes de macOS 26 la opción Glass sale apagada.
- `aiEnabled` (en `Support/Config.swift`) es el interruptor general: Ajustes → IA → Sin IA lo apaga; `Claude.run` y el chat lo respetan. `chat.aiOn` = encendida y la elegida lista.
- **Privacidad y memoria** (2026-12-12, `Support/Privacy.swift`). Primera sección de una ventana de Ajustes con barra lateral (`SettingsWindow`; las demás secciones se mudan ahí después, según la regla de Chris: configuración en ventana, radial para acciones). Se abre desde Ajustes → "Privacidad y memoria…" (reemplazó a la burbuja "Leer lo que escribo", que ahora es una casilla en la ventana). Muestra qué sale del Mac según la IA elegida y en cada acción, qué archivos guarda Clad (con Ver y Borrar) y lo que mira mientras trabajas. **Arreglo de fondo:** el chat ya no usa `--session-id/--resume` (Claude Code dejaba cada conversación en texto plano en `~/.claude/projects/<ruta-de-supportDir>/` por 30 días, con nombre, Sobre ti y páginas resumidas); ahora lleva la conversación en memoria (`ChatWindow.turns`, tope ~12.000 caracteres) y llama con `--no-session-persistence`. La ventana deja borrar esas conversaciones viejas. Todo `claude` que abre Clad va con `Privacy.claudeEnvironment` (`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` y afines: sin métricas, reportes de errores, encuestas ni /feedback). Clad no le manda imágenes a ninguna IA: organizar solo manda nombres de archivo.
- **Lo que me enseñaste** (2026-12-12, `Actions/Learned.swift`, sección de la misma ventana de Ajustes, que ahora abre la burbuja Ajustes → "Memoria y privacidad…"). Chris crea categorías con el nombre que quiera, les da ejemplos (arrastrar o elegir) y opcionalmente una carpeta de destino. Se guarda legible en `supportDir/aprendido/<Categoría>/` (`ejemplo-N.jpg` de 512 px y `destino.txt`); borrar la carpeta = olvidar. Al ordenar (Archivos → Organizar → carpeta → "Imágenes con lo que me enseñaste", o "ordena las fotos con lo que te enseñé" en el chat) compara cada imagen suelta con `VNGenerateImageFeaturePrintRequest` **en el Mac** (las huellas no se guardan): acepta si la distancia cae dentro de lo que se separan los propios ejemplos ×1,25 y es ≥15 % menor que la de la segunda categoría; lo dudoso queda donde está. Usa `Organize.Mode.learned`, el mismo plan + sí + historial. Los destinos elegidos cuentan en `Watched.userDestinations`. Va bien con cosas visualmente distintas (capturas, documentos, recibos, fotos de pantallas); falla con cosas parecidas. Los umbrales no se calibraron con fotos reales.
- **Traducción: quitada.** El usuario no la quiere. (Nota técnica por si vuelve: el framework Translation de Apple se quedó colgado más de 40 s en este Mac, macOS 27.)
- Probar cambios de dibujo o lógica sin tocar archivos reales: compilar todos los `Sources` menos `main.swift` junto a un `main.swift` de prueba que crea un `Pet` y lo dibuja con `cacheDisplay`, o que corre `Tidy.plan(in:)` sobre una carpeta de prueba.

---

# MiniClaude v2: guía para empezar a desarrollar

Esta guía sirve para ti y para Claude Code. Si la copias como `CLAUDE.md` en la raíz del repositorio, Claude Code la lee sola en cada sesión.

## Supuestos (confírmalos o corrígelos)

Todavía no tengo tus respuestas a estas tres preguntas, así que la guía asume lo siguiente:

1. **La v2 compila** con `swiftc` sin errores. Si no, el paso 0 es arreglar eso.
2. **Correo = app Mail de macOS.** Si usas Gmail en el navegador, los pasos 7 y 8 cambian: se usaría la API de Gmail o un conector, no AppleScript.
3. **Música = app Música (Apple Music).** Si usas Spotify, el modo DJ usa el AppleScript de Spotify, que es más limitado.

---

## 0. Requisitos

- Un Mac con Apple Silicon y macOS 14 o más nuevo.
- Las Command Line Tools de Xcode: `xcode-select --install`. Xcode completo es opcional, pero ayuda para depurar.
- Claude Code instalado y con la sesión iniciada (`claude auth login`). Sin esto, MiniClaude funciona igual, pero en modo sin IA.
- git.

## 1. Crear el repositorio

```bash
mkdir -p ~/Proyectos/MiniClaude && cd ~/Proyectos/MiniClaude
git init
# copia aquí MiniClaude.swift (la v2) y este archivo como CLAUDE.md
cat > .gitignore <<'EOF'
/build/
*.app
MiniClaude
ultimo-*.json
.DS_Store
EOF
git add . && git commit -m "MiniClaude v2: punto de partida"
```

Te recomiendo crear también un repositorio privado en GitHub. Así tienes respaldo, y yo puedo trabajar directo en él y abrirte pull requests.

## 2. Compilar y probar

```bash
swiftc -O MiniClaude.swift -o build/MiniClaude && ./build/MiniClaude &
# salir: clic derecho sobre él → Salir   (o: pkill MiniClaude)
```

**Prueba manual mínima** antes de cada commit (usa una carpeta de prueba, no tu Escritorio real):

| Qué | Cómo | Debe pasar |
|---|---|---|
| Sin IA | Clic derecho → desactivar IA y escribir "ayuda" | Lista de comandos, sin llamar a Claude |
| Con IA | "¿cuánto es 15% de 80?" | Respuesta de Haiku |
| Escala a Sonnet | "explícame paso a paso cómo funciona un índice B-tree" | Aviso "se la paso a Sonnet" |
| Confirmación | "ordena el escritorio" | Muestra el plan y espera un "sí" |
| "desde" | "trae el archivo desde descargas" | No toca la tarjeta SD |
| Deshacer | Ordenar dos veces y deshacer dos veces | Vuelve al estado original |
| CPU | Monitor de Actividad con la mascota quieta | Bastante menos que la v1 |

Los registros de deshacer quedan en `~/Library/Application Support/MiniClaude/`.

## 3. Estructura (dividir el archivo único)

Un archivo de ~2.700 líneas ya cuesta mantenerlo. El primer trabajo es dividirlo **sin cambiar el comportamiento**, en un commit aparte:

```
Sources/MiniClaude/
  main.swift            arranque, timer, menú de edición
  Pet/Pet.swift         estado y lógica de la mascota (tick)
  Pet/PetDrawing.swift  dibujo pixel art
  Pet/PetMenu.swift     menú del clic derecho y lo que se le arrastra
  UI/Bubble.swift       globo de texto
  UI/SleepPill.swift    pill en la barra de menús
  Chat/ChatWindow.swift ventana, send(), confirm()
  Chat/Router.swift     Intent, Router.local, Router.parse, helpText
  Chat/Claude.swift     runClaude y los prompts
  Actions/Tidy.swift  Paint.swift  Offload.swift  CacheClean.swift  FileSearch.swift  WebPage.swift
  Support/Store.swift   registros de deshacer
  Support/Media.swift   audioPlaying, videoPlaying, ScreenshotWatcher
```

Para compilar con varios archivos, usa `swiftc -O Sources/MiniClaude/**/*.swift -o build/MiniClaude`, con `shopt -s globstar` en bash, o pasa a un `Package.swift`.

## 4. Reglas del diseño (no romperlas)

1. **La IA nunca ejecuta.** Haiku solo devuelve un JSON con una `accion` de una lista fija (`Intent`). Ejecuta el código Swift.
2. **Todo lo que mueve o borra pregunta antes**, mostrando el plan concreto: cuántos archivos, a dónde. Solo se salta la pregunta un clic explícito en el menú.
3. **Todo se puede deshacer o es recuperable.** Lo que se mueve queda registrado en `Store` antes de tocar el original. Lo que se elimina va a la papelera. El único borrado definitivo es la caché, y se avisa.
4. **El contenido de terceros no decide nada.** Una página web, un correo o una nota se procesan en una llamada aparte (`conversation: false`), sin herramientas o solo con `WebSearch`. Su resultado se muestra, pero nunca pasa por `Router.parse`.
5. **Funciona sin IA.** Toda acción nueva necesita su versión por palabras clave en `Router.local`, aunque sea básica.
6. **Mínimo de datos a Claude.** Para ordenar archivos se mandan nombres, nunca contenidos. Para resumir correos, solo los del período pedido.
7. **Modelo:** Haiku por defecto. Sonnet solo cuando Haiku marca `"dificil": true`. Opus no.

**Cómo se agrega una acción nueva:**
1. Un `case` en `Intent`.
2. Una línea en `routerPrompt` describiendo la `accion`.
3. Un `case` en `Router.parse`.
4. Las palabras clave en `Router.local`.
5. Un `propose…()` que arme el plan y llame a `confirm(...)`.
6. La ejecución con registro en `Store`.
7. Una línea en `Router.helpText`.

## 5. Funciones de la v2 y orden de trabajo

**Regla:** las funciones que ya existen (ordenar el Escritorio por tipo, colores, buscar por nombre, resumir web, SD, caché, papelera por arrastre) no se modifican. Lo nuevo se agrega con comandos propios. Donde lo nuevo amplía algo que ya existe (organizar, buscar), el comando viejo sigue haciendo exactamente lo mismo.

### Qué hace cada función nueva

| Función | Con IA | Sin IA | ¿Necesita la .app? |
|---|---|---|---|
| **Redacción y corrección** | Copias un texto y pides "corrige", "hazlo más formal" o "redacta un correo para…". Haiku lo hace (Sonnet si es largo) y el resultado queda en el portapapeles | Ortografía y gramática con `NSSpellChecker` (local, viene con macOS) | No |
| **Traducción** | La hace el mismo Haiku. **No necesita otra API** | Framework Translation de Apple (local y gratis, macOS 15 o más nuevo; hay que bajar los idiomas una vez). Verificar la API exacta al implementarlo | No |
| **Organizar y clasificar archivos** | Haiku propone grupos por proyecto o tema a partir de los **nombres** (nunca del contenido), en Escritorio y Descargas. Plan, confirmación y deshacer | Reglas por fecha (año-mes), prefijo del nombre o app de origen | No |
| **Sugerir papelera por desuso** | Igual que sin IA, más una frase de por qué | `kMDItemLastUsedDate` de más de 90 días. Lista con casillas y siempre a la papelera | No |
| **Búsqueda de archivos** | "el PDF donde hablaba del arriendo": Haiku saca las palabras clave y se busca por **contenido** con Spotlight (`mdfind` sin `-name`) | Spotlight por nombre y contenido | No |
| **Buscar notas** | Pregunta libre y Haiku resume lo que encontró | Búsqueda por texto en Notas | **Sí** (automatización de Notas) |
| **Organizar correos** | Haiku propone a qué buzón va cada correo, o cuáles archivar. Plan y confirmación. Nunca borra | Reglas por remitente o asunto | **Sí** (automatización de Mail) |
| **Resumen del día** | Correo, Notas y (propuesta) Calendario y Recordatorios del día o la semana, resumidos en una llamada aparte | Lista simple: correos sin leer, eventos de hoy y notas recientes | **Sí** |
| **Modo DJ** | Por definir: ver la pregunta pendiente en el chat | Controles básicos (reproducir, siguiente, playlist) | **Sí** (automatización de Música) |

### Orden

| # | Paso | Depende de | Por qué en este lugar |
|---|---|---|---|
| 0 | Compilar la v2 y hacer la prueba manual | — | Bloquea todo |
| 1 | Dividir en archivos y crear el repositorio | 0 | Sin cambios de comportamiento |
| 2 | Redacción, corrección y traducción (vía portapapeles) | 1 | Lo que más vas a usar a diario, sin permisos nuevos y con poco riesgo: no toca archivos |
| 3 | Organizar y clasificar archivos, más sugerir papelera | 1 | Tu mayor dolor con archivos. Usa el mismo plan, confirmación y deshacer que ya existen |
| 4 | Búsqueda por contenido | 1 | Cambio chico sobre Spotlight |
| 5 | **Empaquetar como .app firmada** | 1 | Info.plist con `NSAppleEventsUsageDescription` (y `NSCalendarsUsageDescription` si se suma Calendario), firma ad-hoc y abrir al iniciar sesión. **Sin esto no funcionan los pasos 6 al 9** |
| 6 | Buscar notas (solo lectura) | 5 | El más simple de los que usan automatización: sirve para probar los permisos |
| 7 | Resumen del día | 5, 6 | Solo lectura: lee Correo y Notas, pero no cambia nada |
| 8 | Organizar correos | 5, 7 | Escribe en tu correo, así que va después de que la lectura esté probada. Siempre con plan, confirmación y sin borrar |
| 9 | Modo DJ | 5 | Depende de lo que respondas sobre el alcance |

**Sobre redacción y corrección:** el flujo por portapapeles (copias, pides y pegas) funciona en cualquier app sin permisos especiales. Reemplazar el texto seleccionado directamente en otra app necesita permiso de Accesibilidad, que es más invasivo. Lo dejaría para después, si el portapapeles se queda corto.

## 6. Cómo pedirle trabajo a Claude Code

Un paso por sesión, con este formato:

> Lee CLAUDE.md. Haz el paso 2 (redacción, corrección y traducción). Respeta las reglas de la sección 4. Al terminar, dime cómo probarlo a mano y qué casos quedaron fuera.

## 7. Riesgos conocidos

- **Carreras de tiempo:** si un archivo cambia entre que se muestra el plan y el "sí", el plan queda desactualizado. Hay que volver a validar cada archivo justo antes de actuar.
- **Mail con buzones grandes:** AppleScript es lento. Pon un tope de 200 mensajes y córrelo en segundo plano.
- **Notas bloqueadas:** no se pueden leer, así que hay que saltarlas.
- **Cuota de Claude:** Sonnet y la búsqueda web gastan más. Si se nota, agrega un contador diario.
