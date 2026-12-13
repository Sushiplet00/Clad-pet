# Clad

> **Clad no es un producto de Anthropic** ni está afiliado, patrocinado o aprobado por Anthropic. Es un proyecto personal de código abierto. Si eliges Claude Code como IA, Clad llama al programa `claude` que tú instalaste, con tu propia cuenta y tus propias condiciones de uso.

*In English, briefly: Clad is a pixel-art desktop pet for macOS that does small chores (tidy folders, search files, rewrite text, summarize your day). The app and these docs are in Spanish only for now. MIT licensed. Not affiliated with Anthropic.*

Clad es una mascota pixel art que vive en la esquina de tu pantalla en macOS. Pasea por el espacio libre entre ventanas, lee, duerme, hace travesuras, y además te ayuda con tareas chicas:

- **Archivos:** ordenar el Escritorio o Descargas por tipo, fecha o proyecto, sugerir qué mandar a la papelera por desuso, buscar por nombre o por contenido, mandar archivos pesados a una tarjeta SD, limpiar caché.
- **Texto:** corregir, hacerlo más formal, más cercano o más corto, redactar desde cero y dictar notas (con lo que copias al portapapeles).
- **Tu día:** resumen de Calendario, Recordatorios, Notas y Mail; organizar la semana; ordenar correos; clima.
- **Música:** controla Música o Spotify, y una radio con estaciones de Apple Music.

Se maneja con clic derecho sobre el personaje (un menú de burbujas) o escribiéndole en el chat.

**Reglas de diseño que no cambian:** la IA nunca ejecuta nada, solo propone; todo lo que mueve o borra muestra el plan y pregunta antes; todo se puede deshacer o queda en la papelera; y todo funciona también sin IA, en una versión más básica.

## Qué necesitas

- **Un Mac con macOS 14 o más nuevo.** El estilo "Glass" del menú y el modelo de IA de Apple piden macOS 26.
- **Las herramientas de línea de comandos de Xcode** para compilar: `xcode-select --install`. Xcode completo no hace falta.
- **Una IA, si quieres** (se elige en Ajustes → IA). Ninguna tiene cobro extra de parte de Clad:
  - **Modelo de Apple:** gratis y local, en Macs con Apple Intelligence (macOS 26). Se equivoca más que las otras.
  - **Claude Code:** el programa `claude` de Anthropic instalado y con la sesión iniciada. Usa tu suscripción; Clad no tiene clave propia ni cobra nada.
  - **Ollama:** modelos locales, si ya lo tienes instalado.
  - **Sin IA:** funciona igual, con reglas por palabras clave. Lo que más se pierde es el chat libre.

Clad no le manda imágenes a ninguna IA. Para ordenar archivos solo manda los nombres, nunca el contenido.

## Cómo compilarlo e instalarlo

```bash
git clone -b estable https://github.com/sushiplet00/clad-pet.git
cd clad-pet
./build-app.sh
```

`build-app.sh` compila todo, arma el ícono, firma la app de forma local ("ad-hoc"), la copia a `/Applications` (o a `~/Applications` si no tienes permiso) y la abre. Para salir: clic derecho sobre el personaje → Clad → Salir.

### "Desarrollador no identificado"

La app no está firmada con una cuenta de Apple Developer (cuesta 99 USD al año), así que macOS no sabe quién la hizo.

- **Si la compilas tú** con `build-app.sh`, normalmente no ves ningún aviso, porque macOS solo revisa lo que se descarga.
- **Si alguien te pasa la `.app` ya armada**, macOS la va a bloquear. Para abrirla: intenta abrirla una vez, ve a **Ajustes del Sistema → Privacidad y seguridad**, baja hasta el aviso sobre Clad y toca **Abrir igualmente**. Hazlo solo si confías en quien te la pasó: la forma segura es compilarla tú desde el código.

### Permisos

Clad pide cada permiso la primera vez que lo necesita, no al abrir: Automatización (Mail, Notas, Música, Finder), Calendario y Recordatorios, micrófono y reconocimiento de voz (para dictar, siempre en el Mac) y, solo si lo activas, Accesibilidad (para ofrecerte revisar lo que escribes en Notas, TextEdit, Pages o Mail). Como la firma es local, macOS puede volver a pedir Automatización o Accesibilidad después de cada `./build-app.sh`.

**Para que macOS recuerde los permisos entre compilaciones**, firma con un certificado propio (gratis, solo vive en tu Mac): abre Acceso a Llaveros → menú Acceso a Llaveros → Asistente de certificados → Crear un certificado…, ponle un nombre (por ejemplo tu usuario), tipo de identidad "Raíz autofirmada" y tipo de certificado "Firma de código". Después escribe ese nombre en un archivo `.firma` junto a `build-app.sh` (una sola línea; no se sube al repositorio) y vuelve a correr `./build-app.sh`. La primera vez macOS te pide la contraseña del llavero para usar el certificado: elige "Permitir siempre". Sigue sin ser una firma de Apple: no cambia nada para quien descargue la app.

## Tus datos

Lo que Clad lee, mira o escucha mientras trabajas no se guarda. Lo único que guarda es lo que tú le declaras (tu perfil, tus reglas, tus gustos musicales, las categorías que le enseñas) y los registros para deshacer, todo en `~/Library/Application Support/Clad/`, en archivos legibles. En **Ajustes → Privacidad** ves qué sale del Mac según la IA que elegiste, y puedes ver y borrar cada archivo. Nada personal vive en el código.

## Las dos ramas

| Rama | Para qué |
|---|---|
| `estable` | Lo probado. **Descarga esta** si solo quieres usar Clad. |
| `main` | Donde se trabaja día a día. Puede tener cosas a medio probar. |

Cada cierto tiempo, cuando lo de `main` ya se usó sin problemas, se pasa a `estable`:

```bash
git checkout estable && git merge --ff-only main && git push origin estable
```

`estable` nunca recibe cambios directos: solo avanza hasta donde ya está `main`. Así no se separan.

## Hazlo tuyo: nombre y personaje

La licencia es MIT: puedes copiarlo, cambiarlo, ponerle otro nombre y repartirlo, sin pedir permiso y sin tener que devolver tus cambios. Es justamente la idea.

**Cambiar el nombre que se ve.** Todo lo visible dice "Clad". Para cambiarlo por, digamos, "Pepa":

```bash
perl -pi -e 's/\bClad\b/Pepa/g' $(grep -rl 'Clad' Sources build-app.sh)
```

La expresión solo cambia la palabra suelta, no claves internas como `colorClad` (si las cambias, se pierden los ajustes guardados). Revisa con `git diff` antes de compilar.

**Cambiar el nombre interno** (opcional, mejor antes de la primera instalación, porque cambiarlo después hace perder permisos, el inicio automático y el historial de deshacer):

- `build-app.sh`: `APP`, `DEST`, el ejecutable, `CFBundleIdentifier` y `--identifier` (`local.clad`) y `pkill -x Clad`.
- `Sources/Clad/Support/Store.swift`: `supportDir`, la carpeta donde se guardan tus datos.

**Cambiar el personaje:**

- `Sources/Clad/Pet/PetDrawing.swift`: el dibujo, pixel a pixel, en una grilla de 19 de ancho. Al principio del archivo están las coordenadas del cuerpo, los brazos, las patas y los ojos; cada pose y herramienta (escoba, laptop, audífonos…) se dibuja ahí.
- `Sources/Clad/Support/Appearance.swift`: los colores (paletas), los tamaños y el Clad en miniatura de los selectores.
- `make-icon.swift`: el ícono de la app (los colores y la grilla del personaje están al principio).
- Para probar el dibujo sin instalar: compila todos los `Sources` menos `main.swift` junto a un `main.swift` tuyo que cree un `Pet` y lo guarde como imagen con `cacheDisplay`.

**Cambiar el idioma o la variante:** los textos están en español y las instrucciones a la IA piden español de Chile (`Support/AntiSlop.swift`, `Actions/Dictation.swift`, que también prefiere el dictado en `es-CL`). Cambia esas líneas para tu variante.

## Para desarrollar

`CLAUDE.md` es el cuaderno de trabajo del proyecto: el estado de cada función y las decisiones tomadas, escrito para quien siga programando (persona o Claude Code). La estructura está en `Sources/Clad/`: `Pet/` (el personaje), `UI/` (menú, globos, ventanas), `Chat/` (chat y llamadas a la IA), `Actions/` (cada tarea) y `Support/` (ajustes, privacidad, historial).

## Licencia

[MIT](LICENSE).
