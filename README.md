# Clad

> **Clad no es un producto de Anthropic** ni está afiliado, patrocinado o aprobado por Anthropic. Es un proyecto personal de código abierto. Si eliges Claude Code como IA, Clad llama al programa `claude` que tú instalaste, con tu propia cuenta y tus propias condiciones de uso.

*In English, briefly: Clad is a pixel-art desktop pet for macOS that does small chores (tidy folders, search files, rewrite text, summarize your day). The app and these docs are in Spanish only for now. MIT licensed. Not affiliated with Anthropic.*

Clad es una mascota pixel art que vive en la esquina de tu pantalla en macOS. Pasea por el espacio libre entre ventanas, lee, duerme, hace travesuras, y además te ayuda con tareas chicas:

- Ordena el Escritorio o Descargas por tipo, fecha o proyecto, sugiere qué mandar a la papelera por desuso, busca archivos por nombre o por contenido, manda los pesados a una tarjeta SD y limpia la caché.
- Corrige lo que copiaste, lo hace más formal, más cercano o más corto, redacta desde cero y toma notas dictadas.
- Te resume el día con Calendario, Recordatorios, Notas y Mail, organiza tu semana, ordena correos y te dice el clima.
- Controla Música o Spotify y pone una radio con estaciones de Apple Music.

Se maneja con clic derecho sobre el personaje (un menú de burbujas) o escribiéndole en el chat.

Hay cuatro reglas que no cambian: la IA nunca ejecuta nada, solo propone; todo lo que mueve o borra muestra el plan y pregunta antes; todo se puede deshacer o queda en la papelera; y todo funciona también sin IA, en una versión más básica.

## Instalarlo

Clad no se descarga ya armada: bajas el código y tu Mac la arma con un comando. Necesitas un Mac con Apple Silicon y las herramientas de línea de comandos de Xcode (`xcode-select --install`). Se usa a diario en macOS 27 y está preparado para armarse también en macOS 26; en versiones anteriores no se ha probado.

```bash
git clone -b estable https://github.com/sushiplet00/clad-pet.git
cd clad-pet
bash build-app.sh
```

La guía completa, pensada para quien nunca ha compilado nada, está en [INSTALL.md](INSTALL.md): qué IA elegir, qué hacer si macOS dice "desarrollador no identificado", para qué es cada permiso, cómo firmar con tu nombre para que macOS no los vuelva a pedir, cómo ponerle tu propio nombre y qué hacer si algo falla.

La IA es opcional y ninguna tiene cobro de parte de Clad: el modelo de Apple (gratis, dentro del Mac, macOS 26 o más nuevo), Claude Code con tu suscripción (Clad llama al programa `claude` que instalaste; no trae clave propia), Ollama, o ninguna. Clad no le manda imágenes a ninguna IA, y para ordenar archivos solo manda los nombres.

## Tus datos

Lo que Clad lee, mira o escucha mientras trabajas no se guarda. Lo único que guarda es lo que tú le declaras (tu perfil, tus reglas, tus gustos musicales, las categorías que le enseñas) y los registros para deshacer, todo en `~/Library/Application Support/Clad/`, en archivos legibles. En Ajustes > Privacidad ves qué sale del Mac según la IA que elegiste, y puedes ver y borrar cada archivo. Nada personal vive en el código.

## Las dos ramas

| Rama | Para qué |
|---|---|
| `estable` | Lo probado. Descarga esta si solo quieres usar Clad. |
| `main` | Donde se trabaja día a día. Puede tener cosas a medio probar. |

Cada cierto tiempo, cuando lo de `main` ya se usó sin problemas, se pasa a `estable`:

```bash
git checkout estable && git merge --ff-only main && git push origin estable
```

`estable` nunca recibe cambios directos: solo avanza hasta donde ya está `main`. Así no se separan.

## Hazlo tuyo

La licencia es MIT: puedes cambiarle el nombre y el dibujo, y repartirlo, sin pedir permiso y sin tener que devolver tus cambios. Es justamente la idea. Cómo hacerlo, paso a paso, está en [INSTALL.md](INSTALL.md#7-ponerle-tu-nombre).

## Para desarrollar

`CLAUDE.md` es el cuaderno de trabajo del proyecto: el estado de cada función y las decisiones tomadas, escrito para quien siga programando (persona o Claude Code). La estructura está en `Sources/Clad/`: `Pet/` (el personaje), `UI/` (menú, globos, ventanas), `Chat/` (chat y llamadas a la IA), `Actions/` (cada tarea) y `Support/` (ajustes, privacidad, historial).

## Licencia

[MIT](LICENSE).
