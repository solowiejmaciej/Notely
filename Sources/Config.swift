import Foundation

/// HTML file and editor configuration.
///
/// HTML file resolution order:
///   1. `NOTELY_HTML` environment variable
///   2. `defaults write pl.solow.Notely htmlPath "~/path/to/file.html"` (or the "Choose HTML File…" menu item)
///   3. `~/Developer/Notely/Resources/cheatsheet.html` if it exists (development checkout)
///   4. otherwise `~/Library/Application Support/Notely/cheatsheet.html`
/// If the file does not exist, it is created from the copy in `Contents/Resources/`;
/// if that fails, the bundled copy is loaded directly.
enum Config {
    static let defaults = UserDefaults.standard
    static let htmlPathKey = "htmlPath"
    static let editorKey = "editorBundleID"

    static var developerHTMLURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Developer/Notely/Resources/cheatsheet.html")
    }

    static var applicationSupportHTMLURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Notely/cheatsheet.html")
    }

    static var defaultHTMLURL: URL {
        FileManager.default.fileExists(atPath: developerHTMLURL.path) ? developerHTMLURL : applicationSupportHTMLURL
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

    /// Creates the starter HTML file if the configured file does not exist.
    static func ensureHTMLFile() {
        let fm = FileManager.default
        let target = htmlURL
        guard !fm.fileExists(atPath: target.path), let bundled = bundledHTMLURL else { return }
        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: bundled, to: target)
        } catch {
            NSLog("Notely: failed to create \(target.path): \(error)")
        }
    }

    /// The file that will actually be loaded (configured file or bundled fallback).
    static var effectiveHTMLURL: URL? {
        FileManager.default.fileExists(atPath: htmlURL.path) ? htmlURL : bundledHTMLURL
    }

    static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Editors checked in order (the first installed one wins).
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
