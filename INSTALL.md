# Cómo instalar Clad

Esta guía es para quien nunca ha compilado una app. Clad no se descarga ya armada: bajas el código y tu Mac la arma en un par de minutos con un solo comando. Así sabes que lo que corre es lo que está en este repositorio.

Lo que esta guía no pudo comprobar en un Mac de verdad va marcado como *(sin probar)*.

## 1. Antes de empezar

Necesitas:

- Un Mac con Apple Silicon y macOS 26 o 27. Clad se usa a diario en macOS 27. En macOS 26 debería armarse y andar igual, salvo dos detalles menores (ver el paso 2), pero todavía nadie lo ha probado en un Mac con esa versión *(sin probar)*. La app dice que corre desde macOS 14; en 14 y 15 tampoco se ha probado.
- Las herramientas de línea de comandos de Xcode, que traen el compilador de Swift. Se instalan gratis en el paso 2. Xcode completo no hace falta.
- Una IA, si quieres. Clad funciona sin IA, con reglas por palabras clave; lo que más se pierde es el chat libre. Las opciones se eligen después en Ajustes > IA, y ninguna tiene cobro de parte de Clad:
  - El modelo de Apple, gratis y dentro del Mac. Pide macOS 26 o más nuevo y Apple Intelligence activado. Se equivoca más que Claude.
  - Claude Code, el programa `claude` de Anthropic, con la sesión iniciada. Usa tu suscripción a Claude. Clad no trae clave de API propia: le pasa el pedido al `claude` que tú instalaste.
  - Ollama, si ya lo usas, con algún modelo descargado.

Si quieres Claude Code, instálalo con el instalador oficial (instrucciones al día en [code.claude.com](https://code.claude.com/docs/en/setup)) y abre una vez la Terminal para escribir `claude` e iniciar sesión. Clad lo busca en tres lugares: `~/.local/bin/claude` (el instalador oficial), `/opt/homebrew/bin/claude` (Homebrew) y `/usr/local/bin/claude`. Si lo instalaste de otra forma, por ejemplo con npm dentro de nvm, Clad no lo va a encontrar.

## 2. Instalar las herramientas de Xcode

Abre la app Terminal (está en Aplicaciones > Utilidades) y escribe:

```bash
xcode-select --install
```

Aparece una ventana de macOS: toca Instalar y espera a que termine (unos minutos). Si dice que ya están instaladas, sigue al paso 3.

Las herramientas tienen que ser las de tu versión de macOS. Si ya las tenías de antes, revisa en Ajustes del Sistema > General > Actualización de software que no haya una actualización pendiente de "Command Line Tools".

Con las herramientas de macOS 26, Clad se arma sin dos cosas que solo existen en macOS 27: el dictado usa la forma anterior de escuchar el micrófono, y cuando el modelo de Apple falla muestra el mensaje de Apple tal cual en vez de explicarlo en palabras simples. Todo lo demás es igual.

## 3. Bajar el código

Baja la rama `estable`, que es la probada. La rama `main` es donde se trabaja y puede tener cosas a medio probar.

Con git (viene con las herramientas del paso 2):

```bash
git clone -b estable https://github.com/sushiplet00/clad-pet.git
cd clad-pet
```

Sin git: en la página del repositorio, cambia la rama de `main` a `estable` en el selector de arriba a la izquierda, toca Code > Download ZIP y descomprímelo. Después, en la Terminal, escribe `cd ` (con un espacio), arrastra la carpeta descomprimida a la ventana y aprieta Enter.

## 4. Armar e instalar la app

Desde la carpeta del código:

```bash
bash build-app.sh
```

El script compila el código, dibuja el ícono, firma la app y la copia a `/Applications/Clad.app` (o a `Aplicaciones` dentro de tu carpeta de usuario, si no tienes permiso para escribir en la general). Al terminar la abre y escribe `✓ Listo`. La primera vez tarda uno o dos minutos.

Clad no tiene ícono en el Dock: aparece como un personaje chico en una esquina de abajo de la pantalla. Se maneja con clic derecho sobre él (un menú de burbujas) o escribiéndole en el chat. Para cerrarlo: clic derecho > Clad > Salir.

Para que se abra solo al prender el Mac: clic derecho > Clad > Ajustes… > General > Abrir Clad al iniciar sesión.

### Si macOS dice "desarrollador no identificado"

Clad no está firmado con una cuenta de Apple Developer (cuesta 99 USD al año) ni notarizado, así que macOS no sabe quién lo hizo.

Si la armaste tú con `build-app.sh`, normalmente no aparece ningún aviso: macOS revisa lo que se descarga de internet, y esta app la hizo tu propio Mac.

Si alguien te pasó la `Clad.app` ya armada, macOS la va a bloquear. Para abrirla igual: haz doble clic una vez (te va a decir que no se puede abrir), ve a Ajustes del Sistema > Privacidad y seguridad, baja hasta el aviso sobre Clad y toca Abrir igualmente. Hazlo solo si confías en quien te la pasó. Lo más seguro es armarla tú con esta guía.

## 5. Los permisos que pide

Clad pide cada permiso la primera vez que usas la función que lo necesita, no al abrir. Puedes decir que no: esa función no anda y el resto sigue igual. Todos se cambian después en Ajustes del Sistema > Privacidad y seguridad.

| Permiso | Para qué |
|---|---|
| Escritorio, Documentos y Descargas | Ordenar archivos, buscarlos y mandar los pesados a la tarjeta SD. También avisar cuando haces una captura. |
| Volúmenes extraíbles | Copiar archivos a una tarjeta SD. |
| Automatización: Mail | Leer la bandeja de entrada para el resumen del día y mover correos a carpetas (con tu confirmación). Si Mail está cerrado, Clad no lo abre. |
| Automatización: Notas | Buscar en tus notas y sumar las del día al resumen. Solo lee. |
| Automatización: Música o Spotify | Poner, pausar y saltar canciones, decir qué suena y la radio. |
| Automatización: Finder | Mostrarte un archivo en su carpeta. |
| Calendarios | Leer tus eventos para el resumen y agregar los que le pidas, después de mostrártelos. No cambia ni borra los tuyos. |
| Recordatorios | Leer los pendientes para el resumen. No los cambia. |
| Micrófono y reconocimiento de voz | Dictar notas. La transcripción se hace dentro del Mac; si no hay modelo de voz local, no dicta. El audio no se guarda. |
| Accesibilidad | Solo si activas "Leer lo que escribo" en Ajustes > Privacidad: ofrece revisar el párrafo que escribes en Notas, TextEdit, Pages o Mail. Nunca lee campos de contraseña. |

Clad no pide grabación de pantalla y no le manda imágenes a ninguna IA. Para ordenar archivos solo manda los nombres.

Con la firma que viene por defecto, macOS puede volver a pedir Automatización y Accesibilidad cada vez que corres `build-app.sh`, porque para macOS es una app nueva. El paso 6 lo arregla.

## 6. Firmar con tu propio nombre (opcional)

Si vas a recompilar seguido, conviene firmar con un certificado tuyo. Es gratis, vive solo en tu llavero, y con él macOS reconoce que cada versión nueva es la misma app y recuerda los permisos.

1. Abre Acceso a Llaveros. En macOS 15 o más nuevo no sale entre las apps: búscalo con Spotlight (Cmd + Espacio, "Acceso a Llaveros").
2. En la barra de menús: Acceso a Llaveros > Asistente de certificados > Crear un certificado…
3. Ponle un nombre (tu usuario o un apodo). Tipo de identidad: Raíz autofirmada. Tipo de certificado: Firma de código.
4. Marca "Dejarme anular los valores por omisión" y, cuando pregunte por la información del certificado, deja el correo en blanco. Lo que escribas ahí queda dentro de la app firmada y lo puede leer cualquiera a quien se la pases.
5. Termina el asistente con los valores que trae. El certificado queda en el llavero Inicio de sesión.
6. En la carpeta del código, crea un archivo llamado `.firma` con el nombre exacto del certificado en una sola línea:

   ```bash
   echo "TuNombre" > .firma
   ```

7. Vuelve a correr `bash build-app.sh`. Debería decir `Firmando con "TuNombre"…`. La primera vez macOS pide la contraseña del llavero para usar el certificado: elige Permitir siempre.

En vez del archivo puedes usar la variable `CLAD_SIGN_ID="TuNombre" bash build-app.sh`. El archivo `.firma` no se sube al repositorio.

Esto no es una firma de Apple: para quien reciba tu app ya armada, sigue saliendo "desarrollador no identificado".

## 7. Ponerle tu nombre

La licencia es MIT: puedes cambiarle el nombre, el dibujo y lo que quieras, y repartirlo, sin pedir permiso. Lo único que pide es que dejes el archivo `LICENSE` con el aviso original.

Hazlo antes de la primera instalación si puedes. Cambiar el nombre después es, para macOS, instalar otra app: se pierden los permisos, el inicio automático, los ajustes y el historial para deshacer.

Para que se llame, por ejemplo, Pepa, desde la carpeta del código:

```bash
perl -pi -e 's/\bClad\b/Pepa/g' $(grep -rl 'Clad' Sources build-app.sh)
perl -pi -e 's/local\.clad/local.pepa/g' $(grep -rl 'local\.clad' Sources build-app.sh)
git diff
```

La primera línea cambia la palabra Clad en todo lo que se ve (menús, chat, globos, textos de los permisos) y también el nombre de la app (`Pepa.app`) y la carpeta donde guarda tus datos. Solo cambia la palabra suelta: claves internas como `colorCladPropio` se quedan igual, y está bien. La segunda cambia el identificador interno (`local.clad`), que es como macOS distingue una app de otra; si dos personas instalan versiones con el mismo identificador en el mismo Mac, se pisan. `git diff` te muestra todo lo que cambió antes de compilar *(sin probar de punta a punta en un Mac)*.

La carpeta `Sources/Clad` puede quedar con ese nombre: no se ve en ningún lado.

Para cambiar el personaje:

- `Sources/Clad/Pet/PetDrawing.swift` tiene el dibujo, pixel a pixel, en una grilla de 19 de ancho. Al principio están las coordenadas del cuerpo, los brazos, las patas y los ojos; más abajo, cada pose y cada objeto (escoba, laptop, audífonos).
- `Sources/Clad/Support/Appearance.swift` tiene las paletas de color y los tamaños.
- `make-icon.swift` dibuja el ícono de la app (colores y grilla al principio).

Los textos están en español de Chile, y las instrucciones a la IA también lo piden (`Sources/Clad/Support/AntiSlop.swift`). El dictado prefiere `es-CL` (`Sources/Clad/Actions/Dictation.swift`). Cambia esas líneas para tu variante.

## 8. Si algo falla

### `xcrun: error: invalid active developer path` o `swiftc: command not found`

Faltan las herramientas de Xcode. Vuelve al paso 2.

### `permission denied: ./build-app.sh`

El ZIP no guardó el permiso de ejecución. Usa `bash build-app.sh`, como dice el paso 4.

### Errores de compilación que nombran `__installTap`, `NSGlassEffectView` o `LanguageModelError`

Este código ya no debería pedir nada de macOS 27 con las herramientas de macOS 26. Si igual aparecen, es probable que tengas una versión de las herramientas que no calza con tu macOS: actualízalas (paso 2). Si sigue fallando, abre un issue en el repositorio con el error completo.

### `⚠︎ No encontré el certificado "…" en el llavero: firmo ad-hoc.`

El nombre de `.firma` no calza con el del certificado. Para ver los nombres exactos: `security find-identity -p codesigning`. Ojo con espacios y mayúsculas.

### Termina con `✓ Listo` pero no ves al personaje

No tiene ícono en el Dock. Búscalo en las esquinas de abajo de cada pantalla. Si no está, ábrelo desde Aplicaciones.

### Cada vez que compilas vuelve a pedir permisos

Es la firma ad-hoc. Firma con tu certificado (paso 6).

### En Ajustes > IA, Claude Code sale apagado

Clad no encontró el programa `claude` en los tres lugares del paso 1. En la Terminal, `which claude` te dice dónde está. Reinstálalo con el instalador oficial.

### El chat dice que llegaste al límite de uso

Es el límite de tu suscripción a Claude, no de Clad. Si tienes el modelo de Apple u Ollama listos, Clad te pregunta si quieres cambiar.

## 9. Actualizar y desinstalar

Para actualizar, en la carpeta del código:

```bash
git pull
bash build-app.sh
```

Si bajaste el ZIP, baja uno nuevo y corre `bash build-app.sh` desde ahí. Tus ajustes y datos se conservan, porque viven fuera de la app.

Para desinstalar: sal de Clad, manda `Clad.app` a la papelera y, si quieres borrar también lo que guardó:

```bash
rm -rf ~/Library/Application\ Support/Clad
defaults delete local.clad
```

Lo que Clad guarda ahí es lo que tú le declaraste (tu perfil, tus reglas, tus gustos musicales, lo que le enseñaste) y los registros para deshacer. También se puede revisar y borrar archivo por archivo en Ajustes > Privacidad.
