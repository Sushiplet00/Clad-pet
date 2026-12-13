import Cocoa

// MARK: - Lo que se le suelta encima: carpetas que nunca hay que ordenar ni tirar a la papelera

enum Dropped {
    static func isProtected(_ u: URL) -> Bool {
        let p = u.standardizedFileURL.resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let exact = ["/", home, "/Users", "/Applications", "/System", "/Library", "/Volumes", "/private", "/usr", "/bin", "/sbin", "/opt",
                     home + "/Desktop", home + "/Documents", home + "/Downloads", home + "/Library", home + "/Movies",
                     home + "/Music", home + "/Pictures", home + "/Public", home + "/Applications"]
        if exact.contains(p) { return true }
        for prefix in ["/System/", "/Library/", "/usr/", "/bin/", "/sbin/", "/private/", home + "/Library/"] where p.hasPrefix(prefix) { return true }
        if (try? u.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true { return true }   // la raíz de un disco
        return false
    }

    static func isFolder(_ u: URL) -> Bool {
        let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return v?.isDirectory == true && v?.isPackage != true
    }

    static func label(_ urls: [URL]) -> String {
        if urls.count == 1 { return (isFolder(urls[0]) ? "📁 " : "📄 ") + urls[0].lastPathComponent }
        let folders = urls.filter(isFolder).count, files = urls.count - folders
        var parts: [String] = []
        if folders > 0 { parts.append("\(folders) carpeta" + (folders > 1 ? "s" : "")) }
        if files > 0 { parts.append("\(files) archivo" + (files > 1 ? "s" : "")) }
        return parts.joined(separator: " y ")
    }
}
