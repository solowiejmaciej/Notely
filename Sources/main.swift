import AppKit

// Entry point: an agent app (LSUIElement) — menu bar icon only, no Dock icon.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
