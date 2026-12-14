// Clad: una mascota pixelada que pasea por la pantalla, reacciona al cursor,
// baila cuando suena música, se sienta a mirar cuando ves un video y te deja chatear con Claude Haiku.
// Armar la app:  ./build-app.sh   (compila todo Sources/, firma e instala /Applications/Clad.app)
// Salir: clic derecho sobre él → Clad → Salir

import Cocoa
import CoreAudio
import IOKit.pwr_mgt
import ServiceManagement


// MARK: - Arranque

let app = NSApplication.shared

// Una sola copia: si ya hay otra corriendo, no abre una segunda mascota
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != .current }) {
    exit(0)
}

// La app se llamaba MiniClaude: trae sus ajustes y su carpeta (Store.swift → Legacy) y cierra la copia vieja si sigue abierta
Legacy.migrateDefaults()
_ = supportDir
Legacy.quitOldApp()

// Trae los registros de deshacer y el tamaño de la SD de la versión suelta anterior (~/MiniClaude)
do {
    let fm = FileManager.default
    let old = fm.homeDirectoryForCurrentUser.appendingPathComponent("MiniClaude")
    for n in ["ultimo-orden.json", "ultimo-color.json", "ultimo-sd.json"] {
        let from = old.appendingPathComponent(n), to = supportDir.appendingPathComponent(n)
        if fm.fileExists(atPath: from.path) && !fm.fileExists(atPath: to.path) { try? fm.moveItem(at: from, to: to) }
    }
    if UserDefaults.standard.object(forKey: "sdThreshold") == nil,
       let v = UserDefaults(suiteName: "MiniClaude")?.object(forKey: "sdThreshold") as? Int64 {
        UserDefaults.standard.set(v, forKey: "sdThreshold")
    }
}
app.setActivationPolicy(.accessory)          // sin ícono en el Dock
ClaudeFinder.lookUpInBackground()            // si `claude` no está en las carpetas de siempre, le pregunta a tu Terminal

let vf = NSScreen.main!.visibleFrame
let start = CGPoint(x: vf.midX, y: vf.minY)
let win = NSWindow(contentRect: NSRect(x: start.x - W / 2, y: start.y, width: W, height: H),
                   styleMask: .borderless, backing: .buffered, defer: false)
win.isOpaque = false
win.backgroundColor = .clear
win.hasShadow = false
win.level = .floating
win.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

let pet = Pet(window: win, start: start)
win.contentView = pet
win.orderFrontRegardless()

// Atajos de edición (copiar/pegar) en el chat, ya que la app no tiene barra de menú propia
let mainMenu = NSMenu()
let editItem = NSMenuItem()
let editMenu = NSMenu(title: "Edición")
editMenu.addItem(withTitle: "Cortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
editMenu.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
editMenu.addItem(withTitle: "Pegar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
editMenu.addItem(withTitle: "Seleccionar todo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
editItem.submenu = editMenu
mainMenu.addItem(editItem)
app.mainMenu = mainMenu

let screenshots = ScreenshotWatcher { pet.snap() }
pet.sense.start()                            // app al frente, portapapeles, Descargas, tarjetas de cámara

let pill = SleepPill(pet: pet)
pet.onSleepChange = { [weak pill] asleep in pill?.update(asleep: asleep) }
pet.onDictationChange = { [weak pill] in pill?.update(asleep: pet.sleepMode) }

// Primer arranque: "Sobre ti", una sola vez ("Ahora no" también cuenta). Después vive en Ajustes → Sobre ti
if !Profile.exists && !Profile.asked {
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { pet.say("¡hola!", 1.5); ProfileWindow.shared.show(pet: pet, firstRun: true) }
}

// Primer arranque después del cambio de nombre: "Abrir al iniciar sesión" era de MiniClaude.app y no se puede traer
if Legacy.hadOldApp && SMAppService.mainApp.status != .enabled {
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
        pet.say("ahora me llamo Clad. Si me abría al iniciar sesión, actívalo otra vez en Ajustes → General", 7)
    }
}

let timer = Timer(timeInterval: 1.0 / 60, target: pet, selector: #selector(Pet.tick), userInfo: nil, repeats: true)
RunLoop.main.add(timer, forMode: .common)
app.run()
