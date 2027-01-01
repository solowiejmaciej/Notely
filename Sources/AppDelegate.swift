import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import WebKit

/// Receives `window.webkit.messageHandlers.copy.postMessage(text)` from the HTML page
/// and writes the text to the system pasteboard (navigator.clipboard is often blocked for file:// pages).
final class CopyMessageHandler: NSObject, WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let text = message.body as? String, !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, WKNavigationDelegate {
    static let popoverSize = NSSize(width: 740, height: 540)

    var statusItem: NSStatusItem!
    let popover = NSPopover()
    var webView: WKWebView!
    var contextMenu: NSMenu!
    var launchAtLoginItem: NSMenuItem!
    var localKeyMonitor: Any?
    var globalClickMonitor: Any?
    var loadedURL: URL?
    var loadedModificationDate: Date?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        Config.ensureHTMLFile()
        buildMainMenu()
        buildStatusItem()
        buildPopover()
        buildContextMenu()
        loadHTML()
        #if NOTELY_SELFTEST
        if CommandLine.arguments.contains("--self-test") { SelfTest(app: self).start() }
        #endif
    }

    // MARK: - Status item

    func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        let image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Notely")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.toolTip = "Notely — model cheat sheet"
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return togglePopover() }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    // MARK: - Popover

    func buildPopover() {
        let frame = NSRect(origin: .zero, size: Self.popoverSize)

        let effectView = NSVisualEffectView(frame: frame)
        effectView.material = .popover
        effectView.state = .followsWindowActiveState
        effectView.blendingMode = .behindWindow
        effectView.autoresizingMask = [.width, .height]

        let configuration = WKWebViewConfiguration()
        let contentController = configuration.userContentController
        contentController.add(CopyMessageHandler(), name: "copy")
        contentController.addUserScript(WKUserScript(
            source: "document.documentElement.classList.add('native');",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true))

        webView = WKWebView(frame: frame, configuration: configuration)
        webView.autoresizingMask = [.width, .height]
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = self
        webView.allowsMagnification = false
        webView.allowsBackForwardNavigationGestures = false
        effectView.addSubview(webView)

        let controller = NSViewController()
        controller.view = effectView
        controller.preferredContentSize = Self.popoverSize

        popover.contentViewController = controller
        popover.contentSize = Self.popoverSize
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        reloadIfChanged()
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        popover.contentViewController?.view.window?.makeFirstResponder(webView)
        statusItem.button?.highlight(true)
        installMonitors()
    }

    func popoverDidShow(_ notification: Notification) {
        statusItem.button?.highlight(true)
        installMonitors()
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
        removeMonitors()
    }

    func installMonitors() {
        removeMonitors()
        // Esc closes, ⌘R reloads, ⌘Q quits — also while WKWebView has focus.
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let key = event.charactersIgnoringModifiers?.lowercased()
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.popover.isShown else { return false }
                if keyCode == 53 { // Esc
                    self.popover.performClose(nil)
                    return true
                }
                guard flags == .command else { return false }
                switch key {
                case "r": self.reloadHTML(); return true
                case "q": NSApp.terminate(nil); return true
                case "w": self.popover.performClose(nil); return true
                default: return false
                }
            }
            return handled ? nil : event
        }
        // Clicking outside (in another app / on the desktop) closes the popover.
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.popover.isShown else { return }
                self.popover.performClose(nil)
            }
        }
    }

    func removeMonitors() {
        if let monitor = localKeyMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = globalClickMonitor { NSEvent.removeMonitor(monitor) }
        localKeyMonitor = nil
        globalClickMonitor = nil
    }

    // MARK: - HTML

    func loadHTML() {
        guard let url = Config.effectiveHTMLURL else {
            webView.loadHTMLString(Self.errorPage(Config.htmlURL.path), baseURL: nil)
            return
        }
        loadedModificationDate = Config.modificationDate(of: url)
        if loadedURL == url, webView.url != nil {
            webView.reloadFromOrigin()
        } else {
            loadedURL = url
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    func reloadIfChanged() {
        let current = Config.effectiveHTMLURL
        if current != loadedURL || (current.flatMap(Config.modificationDate(of:)) != loadedModificationDate) {
            loadHTML()
        }
    }

    @objc func reloadHTML() {
        Config.ensureHTMLFile()
        loadHTML()
    }

    static func errorPage(_ path: String) -> String {
        """
        <html><body style="font:13px -apple-system;color:gray;display:grid;place-items:center;height:90vh;background:transparent">
        <div style="text-align:center"><b>HTML file not found</b><br><code>\(path)</code></div></body></html>
        """
    }

    // Open http(s) links in the default browser instead of the popover.
    /// Number of completed page loads (used by the self-test).
    var navigationFinishCount = 0

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        navigationFinishCount += 1
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
           let scheme = url.scheme?.lowercased(),
           ["http", "https", "mailto"].contains(scheme) {
            NSWorkspace.shared.open(url)
            return .cancel
        }
        return .allow
    }

    // MARK: - Context menu

    func buildContextMenu() {
        let menu = NSMenu()
        menu.addItem(menuItem("Reload HTML", #selector(reloadHTML), key: "r", symbol: "arrow.clockwise"))
        menu.addItem(menuItem("Open HTML File in Editor", #selector(openInEditor), key: "e", symbol: "square.and.pencil"))
        menu.addItem(menuItem("Show File in Finder", #selector(revealInFinder), symbol: "folder"))
        menu.addItem(menuItem("Choose HTML File…", #selector(chooseHTMLFile), symbol: "doc.badge.gearshape"))
        menu.addItem(.separator())
        launchAtLoginItem = menuItem("Launch at Login", #selector(toggleLaunchAtLogin))
        menu.addItem(launchAtLoginItem)
        menu.addItem(.separator())
        menu.addItem(menuItem("Quit Notely", #selector(quit), key: "q"))
        contextMenu = menu
    }

    func menuItem(_ title: String, _ action: Selector, key: String = "", symbol: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return item
    }

    func showContextMenu() {
        if popover.isShown { popover.performClose(nil) }
        updateLaunchAtLoginItem()
        statusItem.menu = contextMenu
        statusItem.button?.performClick(nil) // blocks until the menu closes
        statusItem.menu = nil
    }

    @objc func openInEditor() {
        Config.ensureHTMLFile()
        let url = Config.htmlURL
        guard FileManager.default.fileExists(atPath: url.path) else { NSSound.beep(); return }
        let workspace = NSWorkspace.shared
        for bundleID in Config.editorCandidates {
            if let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) {
                workspace.open([url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }
        workspace.open(url)
    }

    @objc func revealInFinder() {
        guard let url = Config.effectiveHTMLURL else { NSSound.beep(); return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc func chooseHTMLFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose an HTML File for Notely"
        panel.allowedContentTypes = [.html]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = Config.htmlURL.deletingLastPathComponent()
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            Config.setHTMLURL(url)
            loadHTML()
        }
    }

    // MARK: - Launch at login (SMAppService, macOS 13+)

    func updateLaunchAtLoginItem() {
        switch SMAppService.mainApp.status {
        case .enabled: launchAtLoginItem.state = .on
        case .requiresApproval: launchAtLoginItem.state = .mixed
        default: launchAtLoginItem.state = .off
        }
    }

    @objc func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Could not change the login item setting"
            alert.informativeText = """
            \(error.localizedDescription)

            Add Notely manually: System Settings → General → Login Items → "+" → /Applications/Notely.app
            """
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "OK")
            if alert.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
        }
        updateLaunchAtLoginItem()
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Main menu (invisible, but provides ⌘C / ⌘A / ⌘Q shortcuts inside WKWebView)

    func buildMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Notely", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }
}
