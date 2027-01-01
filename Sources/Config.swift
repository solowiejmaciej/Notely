import Foundation

/// Konfiguracja ścieżki do pliku HTML i edytora.
///
/// Kolejność wyboru pliku HTML:
///   1. zmienna środowiskowa `NOTELY_HTML`
///   2. `defaults write pl.solow.Notely htmlPath "~/ścieżka/plik.html"` (lub menu „Wybierz plik HTML…”)
///   3. domyślnie `~/Developer/Notely/Resources/cheatsheet.html`
/// Jeśli plik nie istnieje, tworzony jest z kopii w `Contents/Resources/`,
/// a gdy to się nie uda – ładowana jest bezpośrednio wersja z bundla.
enum Config {
    static let defaults = UserDefaults.standard
    static let htmlPathKey = "htmlPath"
    static let editorKey = "editorBundleID"

    static var defaultHTMLURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Developer/Notely/Resources/cheatsheet.html")
    }

    static var htmlURL: URL {
        let env = ProcessInfo.processInfo.environment["NOTELY_HTML"]
        if let path = env ?? defaults.string(forKey: htmlPathKey), !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        }
        return defaultHTMLURL
    }

    static func setHTMLURL(_ url: URL?) {
        if let url { defaults.set(url.path, forKey: htmlPathKey) } else { defaults.removeObject(forKey: htmlPathKey) }
    }

    static var bundledHTMLURL: URL? {
        Bundle.main.url(forResource: "cheatsheet", withExtension: "html")
    }

    /// Tworzy startowy plik HTML, jeśli skonfigurowany plik nie istnieje.
    static func ensureHTMLFile() {
        let fm = FileManager.default
        let target = htmlURL
        guard !fm.fileExists(atPath: target.path), let bundled = bundledHTMLURL else { return }
        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: bundled, to: target)
        } catch {
            NSLog("Notely: nie udało się utworzyć \(target.path): \(error)")
        }
    }

    /// Plik, który faktycznie zostanie załadowany (konfiguracja lub fallback z bundla).
    static var effectiveHTMLURL: URL? {
        FileManager.default.fileExists(atPath: htmlURL.path) ? htmlURL : bundledHTMLURL
    }

    static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Edytory sprawdzane po kolei (pierwszy zainstalowany wygrywa).
    static var editorCandidates: [String] {
        [defaults.string(forKey: editorKey),
         "com.microsoft.VSCode",
         "com.todesktop.230313mzl4w4u92", // Cursor
         "dev.zed.Zed",
         "com.sublimetext.4",
         "com.panic.Nova",
         "com.barebones.bbedit",
         "com.apple.TextEdit"].compactMap { $0 }
    }
}
