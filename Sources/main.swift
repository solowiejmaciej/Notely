import AppKit

// Punkt wejścia: aplikacja typu "agent" (LSUIElement) – tylko ikona na pasku menu.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
