import Cocoa
import CoreAudio
import IOKit.pwr_mgt

// MARK: - Qué está pasando en el Mac

/// ¿La salida de audio predeterminada está sonando?
func audioPlaying() -> Bool {
    var dev = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                          mScope: kAudioObjectPropertyScopeGlobal,
                                          mElement: kAudioObjectPropertyElementMain)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr
    else { return false }
    var running: UInt32 = 0
    size = UInt32(MemoryLayout<UInt32>.size)
    addr.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
    guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &running) == noErr else { return false }
    return running != 0
}

/// Navegadores y reproductores que piden "no apagar la pantalla" mientras muestran video.
let videoApps = ["com.google.Chrome", "com.apple.Safari", "org.mozilla.firefox", "company.thebrowser",
                 "com.brave.Browser", "com.microsoft.edgemac", "com.operasoftware.Opera",
                 "com.apple.QuickTimePlayerX", "com.colliderli.iina", "org.videolan.vlc", "com.apple.TV"]

/// ¿Algún navegador o reproductor está reproduciendo video?
func videoPlaying() -> Bool {
    var raw: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
          let dict = raw?.takeRetainedValue() as NSDictionary? else { return false }
    for (k, v) in dict {
        guard let pid = (k as? NSNumber)?.int32Value, let list = v as? [[String: Any]] else { continue }
        let keepsScreenOn = list.contains {
            let type = $0["AssertType"] as? String ?? ""
            let name = $0["AssertName"] as? String ?? ""
            return type == "NoDisplaySleepAssertion" || type == "PreventUserIdleDisplaySleep" || name.contains("Video")
        }
        if keepsScreenOn, let bid = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
           videoApps.contains(where: { bid.hasPrefix($0) }) { return true }
    }
    return false
}

// MARK: - Detectar capturas de pantalla (vigila la carpeta donde macOS las guarda)

final class ScreenshotWatcher {
    let folder: URL
    let onShot: () -> Void
    var seen = Set<String>()
    var source: DispatchSourceFileSystemObject?
    static let prefixes = ["captura de pantalla", "grabación de pantalla", "screenshot", "screen shot", "screen recording"]

    /// La carpeta configurada en macOS para las capturas (por defecto, el Escritorio)
    static func defaultFolder() -> URL {
        if let loc = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            return URL(fileURLWithPath: (loc as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }

    init(folder: URL = ScreenshotWatcher.defaultFolder(), onShot: @escaping () -> Void) {
        self.folder = folder; self.onShot = onShot
        seen = Set(shots())
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        src.setEventHandler { [weak self] in self?.check() }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    func shots() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { name in ScreenshotWatcher.prefixes.contains { name.lowercased().hasPrefix($0) } }
    }

    func check() {
        let now = shots()
        let fresh = now.filter { !seen.contains($0) }
        seen.formUnion(now)
        if !fresh.isEmpty { onShot() }
    }
}
