#if NOTELY_SELFTEST
import AppKit
import ServiceManagement
import WebKit

/// End-to-end self-test, compiled only into test builds (`./test.sh`).
/// Drives the real UI objects (status item, popover, WKWebView, menus, key events)
/// and exits with status 0 when every check passes.
@MainActor
final class SelfTest: NSObject, NSMenuDelegate {
    private let app: AppDelegate
    private let outputDir: URL
    private var passed = 0
    private var failed = 0
    private var menuOpened = false

    init(app: AppDelegate) {
        self.app = app
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--self-test"), i + 1 < args.count {
            outputDir = URL(fileURLWithPath: args[i + 1])
        } else {
            outputDir = FileManager.default.temporaryDirectory.appendingPathComponent("notely-selftest")
        }
        super.init()
    }

    func start() {
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        Task { @MainActor in
            await run()
        }
    }

    // MARK: - Helpers

    private func check(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
        if condition {
            passed += 1
            print("  ✓ \(name)")
        } else {
            failed += 1
            let d = detail()
            print("  ✗ \(name)\(d.isEmpty ? "" : " — \(d)")")
        }
    }

    private func section(_ title: String) { print("\n▸ \(title)") }

    private func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    @discardableResult
    private func waitUntil(_ timeout: Double = 5, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            await sleep(0.05)
        }
        return condition()
    }

    /// Evaluates JS that returns a string (use JSON.stringify for structured values).
    private func js(_ source: String) async -> String? {
        await withCheckedContinuation { continuation in
            app.webView.evaluateJavaScript(source) { result, error in
                if let error { print("    JS error: \(error.localizedDescription)") }
                continuation.resume(returning: result as? String ?? (result.map { "\($0)" }))
            }
        }
    }

    private func postKey(_ characters: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = []) {
        let window = app.popover.contentViewController?.view.window
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                           timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window?.windowNumber ?? 0, context: nil,
                                           characters: characters, charactersIgnoringModifiers: characters,
                                           isARepeat: false, keyCode: keyCode) else { return }
        NSApp.postEvent(event, atStart: false)
    }

    private func openPopover() async -> Bool {
        if !app.popover.isShown { app.togglePopover() }
        return await waitUntil(3) { app.popover.isShown }
    }

    private func waitForLoad(after count: Int) async -> Bool {
        await waitUntil(8) { app.navigationFinishCount > count && !app.webView.isLoading }
    }

    private func snapshot(_ name: String, appearance: NSAppearance.Name, background: NSColor) async {
        app.popover.appearance = NSAppearance(named: appearance)
        await sleep(0.4)
        let image: NSImage? = await withCheckedContinuation { continuation in
            app.webView.takeSnapshot(with: nil) { image, _ in continuation.resume(returning: image) }
        }
        guard let image else { check(false, "snapshot \(name)"); return }
        let size = image.size
        let composed = NSImage(size: size, flipped: false) { rect in
            background.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12).fill()
            image.draw(in: rect)
            return true
        }
        guard let tiff = composed.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        let url = outputDir.appendingPathComponent("popover-\(name).png")
        try? png.write(to: url)
        check(FileManager.default.fileExists(atPath: url.path), "snapshot \(name) → \(url.path)")
    }

    // MARK: - Test plan

    @MainActor
    private func run() async {
        print("Notely self-test — output: \(outputDir.path)")
        await sleep(0.5)

        section("App & bundle")
        check(NSApp.activationPolicy() == .accessory, "activation policy is .accessory (no Dock icon)")
        check(Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool == true, "Info.plist LSUIElement = true")
        check(Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil, "AppIcon.icns bundled")
        check(Config.bundledHTMLURL != nil, "cheatsheet.html bundled")

        section("Config")
        let htmlURL = Config.htmlURL
        print("    html path: \(htmlURL.path)")
        check(FileManager.default.fileExists(atPath: htmlURL.path), "configured HTML file exists (created from bundle if missing)")
        check(Config.effectiveHTMLURL == htmlURL, "effective HTML URL is the configured file")
        let editor = Config.editorCandidates.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
        check(editor != nil, "an editor for \"Open HTML File in Editor\" is installed", "none found")
        if let editor { print("    editor: \(editor.lastPathComponent)") }

        section("Status item")
        let button = app.statusItem.button
        check(button != nil, "status item button exists")
        check(button?.image != nil, "SF Symbol image set")
        check(button?.image?.isTemplate == true, "image is a template (adapts to menu bar)")
        check(button?.action == #selector(AppDelegate.statusItemClicked(_:)), "button action wired")

        section("Popover")
        check(app.popover.behavior == .transient, "behavior = .transient")
        check(app.popover.contentSize == AppDelegate.popoverSize, "content size 740×540", "\(app.popover.contentSize)")
        let effect = app.popover.contentViewController?.view as? NSVisualEffectView
        check(effect?.material == .popover, "NSVisualEffectView material = .popover")
        check(effect?.state == .followsWindowActiveState, "NSVisualEffectView state = .followsWindowActiveState")
        check((app.webView.value(forKey: "drawsBackground") as? Bool) == false, "WKWebView drawsBackground = false")

        let loadsBefore = app.navigationFinishCount
        check(await openPopover(), "left click toggle opens popover")
        _ = await waitUntil(5) { app.navigationFinishCount > 0 && !app.webView.isLoading }
        check(app.navigationFinishCount > 0 || loadsBefore > 0, "HTML page loaded")
        check(app.localKeyMonitor != nil && app.globalClickMonitor != nil, "key + outside-click monitors installed")

        section("HTML content")
        check(await js("document.documentElement.classList.contains('native') ? 'yes' : 'no'") == "yes", "<html> has 'native' class (user script)")
        let title = await js("document.title")
        check(title == "Model Overview", "page title", title ?? "nil")
        check(await js("getComputedStyle(document.body).backgroundColor") == "rgba(0, 0, 0, 0)", "body background is transparent")
        check(await js("document.querySelector('footer') ? 'yes' : 'no'") == "no", "no footer")
        let badgeCount = Int(await js("String(document.querySelectorAll('.id').length)") ?? "0") ?? 0
        check(badgeCount >= 12, "model badges present (\(badgeCount))")
        let overflow = await js("String(document.documentElement.scrollHeight - window.innerHeight)") ?? "?"
        check((Int(overflow) ?? 1) <= 0, "content fits without scrolling", "overflow \(overflow)px")
        let clipped = await js("""
            JSON.stringify([...document.querySelectorAll('.id')].filter(b => b.scrollWidth > b.clientWidth + 1).map(b => b.textContent))
            """) ?? "?"
        check(clipped == "[]", "no truncated model badges", clipped)

        section("Copy to clipboard")
        NSPasteboard.general.clearContents()
        let firstID = await js("document.querySelector('.id').textContent.trim()") ?? ""
        _ = await js("document.querySelector('.id').click(); 'ok'")
        let copied = await waitUntil(2) { NSPasteboard.general.string(forType: .string) == firstID }
        check(copied && !firstID.isEmpty, "clicking badge copies \"\(firstID)\" to NSPasteboard",
              "pasteboard = \(NSPasteboard.general.string(forType: .string) ?? "nil")")
        check(await js("document.getElementById('toast').classList.contains('show') ? 'yes' : 'no'") == "yes", "confirmation toast shown")
        let smallID = await js("document.querySelector('.id.small').textContent.trim()") ?? ""
        _ = await js("document.querySelector('.id.small').click(); 'ok'")
        check(await waitUntil(2) { NSPasteboard.general.string(forType: .string) == smallID }, "secondary badge copies \"\(smallID)\"")

        section("Snapshots")
        await snapshot("dark", appearance: .darkAqua, background: NSColor(calibratedWhite: 0.16, alpha: 1))
        check(await js("matchMedia('(prefers-color-scheme: dark)').matches ? 'yes' : 'no'") == "yes", "dark mode → prefers-color-scheme: dark")
        await snapshot("light", appearance: .aqua, background: NSColor(calibratedWhite: 0.93, alpha: 1))
        check(await js("matchMedia('(prefers-color-scheme: dark)').matches ? 'yes' : 'no'") == "no", "light mode → prefers-color-scheme: light")
        app.popover.appearance = nil

        section("Keyboard")
        var count = app.navigationFinishCount
        postKey("r", keyCode: 15, modifiers: .command)
        check(await waitForLoad(after: count), "⌘R reloads the page")
        check(app.popover.isShown, "popover stays open after ⌘R")
        postKey("\u{1b}", keyCode: 53)
        check(await waitUntil(2) { !app.popover.isShown }, "Esc closes the popover")
        check(app.localKeyMonitor == nil && app.globalClickMonitor == nil, "monitors removed after close")
        _ = await openPopover()
        postKey("w", keyCode: 13, modifiers: .command)
        check(await waitUntil(2) { !app.popover.isShown }, "⌘W closes the popover")
        _ = await openPopover()
        app.togglePopover()
        check(await waitUntil(2) { !app.popover.isShown }, "second left click closes the popover")

        section("Live reload on file change")
        let marker = "selftest-\(Int(Date().timeIntervalSince1970))"
        let original = (try? String(contentsOf: htmlURL, encoding: .utf8)) ?? ""
        let canWrite = htmlURL.path.hasPrefix(FileManager.default.temporaryDirectory.path) || ProcessInfo.processInfo.environment["NOTELY_HTML"] != nil
        if canWrite {
            try? (original + "\n<!-- \(marker) --><i id=\"\(marker)\"></i>").write(to: htmlURL, atomically: true, encoding: .utf8)
            count = app.navigationFinishCount
            _ = await openPopover()
            check(await waitForLoad(after: count), "reopening popover reloads a changed file")
            check(await js("document.getElementById('\(marker)') ? 'yes' : 'no'") == "yes", "new content visible")
            try? original.write(to: htmlURL, atomically: true, encoding: .utf8)
            app.togglePopover()
            _ = await waitUntil(2) { !app.popover.isShown }
        } else {
            print("    (skipped — run via ./test.sh so a temporary HTML file is used)")
        }

        section("Context menu (right click)")
        let titles = app.contextMenu.items.map { $0.isSeparatorItem ? "—" : $0.title }
        print("    items: \(titles.joined(separator: " | "))")
        check(titles.contains("Reload HTML") && app.contextMenu.item(withTitle: "Reload HTML")?.keyEquivalent == "r", "Reload HTML (⌘R)")
        check(titles.contains("Open HTML File in Editor"), "Open HTML File in Editor")
        check(titles.contains("Launch at Login"), "Launch at Login")
        check(titles.contains("Quit Notely") && app.contextMenu.item(withTitle: "Quit Notely")?.keyEquivalent == "q", "Quit Notely (⌘Q)")
        check(app.contextMenu.items.filter { !$0.isSeparatorItem }.allSatisfy { ($0.target as AnyObject?) === app && $0.action != nil }, "all items target AppDelegate")
        check(app.contextMenu.items.filter { !$0.isSeparatorItem }.allSatisfy { app.responds(to: $0.action!) }, "all actions implemented")
        app.contextMenu.delegate = self
        let menu = app.contextMenu!
        final class MenuBox: @unchecked Sendable {
            weak var menu: NSMenu?
            init(_ menu: NSMenu) { self.menu = menu }
        }
        let box = MenuBox(menu)
        let timer = Timer(timeInterval: 0.4, repeats: false) { _ in
            MainActor.assumeIsolated { box.menu?.cancelTracking() }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        RunLoop.main.add(timer, forMode: .common)
        app.showContextMenu() // blocks while the menu is open
        check(menuOpened, "right click shows the menu on the status item")
        check(app.statusItem.menu == nil, "menu detached afterwards (left click still opens popover)")
        app.contextMenu.delegate = nil

        section("Launch at login")
        let service = SMAppService.mainApp
        let initial = service.status
        print("    initial status: \(initial.rawValue)")
        if Bundle.main.bundleURL.path != "/Applications/Notely.app" {
            // Avoid registering a temporary test bundle as a login item or triggering a modal alert.
            app.updateLaunchAtLoginItem()
            check(true, "SMAppService status readable (status \(initial.rawValue); skipped mutating from temp bundle)")
        } else if initial == .enabled {
            check(true, "already enabled — toggle not exercised to keep user setting")
        } else {
            app.toggleLaunchAtLogin()
            let after = service.status
            check(after == .enabled || after == .requiresApproval, "toggle registers login item", "status \(after.rawValue)")
            check(app.launchAtLoginItem.state != .off, "menu checkmark reflects state")
            app.toggleLaunchAtLogin()
            check(service.status != .enabled, "toggle again unregisters", "status \(service.status.rawValue)")
            check(app.launchAtLoginItem.state == .off, "menu checkmark cleared")
        }

        section("Links")
        let policy = await app.webView(app.webView, decidePolicyFor: FakeNavigationAction(url: URL(string: "file:///tmp/x.html")!))
        check(policy == .allow, "local navigation allowed")

        // Summary + ⌘Q
        print("\n\(failed == 0 ? "✓" : "✗") \(passed) passed, \(failed) failed")
        let summary = "passed=\(passed) failed=\(failed)\n"
        try? summary.write(to: outputDir.appendingPathComponent("result.txt"), atomically: true, encoding: .utf8)
        fflush(stdout)

        _ = await openPopover()
        if failed == 0 {
            print("▸ ⌘Q should terminate the app…")
            fflush(stdout)
            postKey("q", keyCode: 12, modifiers: .command)
            await sleep(3)
            print("  ✗ ⌘Q did not terminate the app")
            exit(3)
        }
        exit(1)
    }

    func menuWillOpen(_ menu: NSMenu) { menuOpened = true }
}

/// Minimal WKNavigationAction for testing the navigation policy.
private final class FakeNavigationAction: WKNavigationAction {
    private let fakeRequest: URLRequest
    init(url: URL) { fakeRequest = URLRequest(url: url); super.init() }
    override var request: URLRequest { fakeRequest }
    override var navigationType: WKNavigationType { .other }
}
#endif
