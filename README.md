# Notely

A lightweight, native macOS menu bar app (Swift + AppKit + WebKit, no dependencies).
Clicking the ✦ icon in the menu bar shows a configurable HTML file in a translucent popover.

## Build & install

```bash
./build.sh               # build + generate icon + ad-hoc sign + install to /Applications/Notely.app + launch
./build.sh --no-install  # build only, into ./build/Notely.app
./build.sh --universal   # arm64 + x86_64
```

Requirements: macOS 13+, Xcode Command Line Tools (`swiftc`, `iconutil`, `codesign`).

## Usage

- **Left click** – toggles the popover (Esc, ⌘W or clicking outside closes it).
- **Right click / ⌃-click** – menu: Reload HTML (⌘R), Open HTML File in Editor, Show File in Finder,
  Choose HTML File…, Launch at Login, Quit Notely (⌘Q).
- Clicking a model ID badge copies the ID to the clipboard.

## HTML file

Default: `~/Developer/Notely/Resources/cheatsheet.html` (edits show up the next time the popover opens, or after ⌘R).
If the file does not exist, it is created from the copy bundled in `Notely.app/Contents/Resources/`.

Changing the path:

```bash
defaults write pl.solow.Notely htmlPath "~/path/to/file.html"
defaults write pl.solow.Notely editorBundleID com.microsoft.VSCode   # optional: preferred editor
```

or use the **Choose HTML File…** menu item, or the `NOTELY_HTML` environment variable.

Inside the page a native clipboard bridge is available:
`window.webkit.messageHandlers.copy.postMessage("text")`, and `<html>` gets the `native` class.

## Project layout

```
Sources/            Swift sources (main.swift, AppDelegate.swift, Config.swift)
Resources/          cheatsheet.html (default page) and AppIcon.png (1024×1024 masked icon)
artwork/            full-bleed icon artwork (input for scripts/mask-icon.swift)
scripts/            mask-icon.swift – turns artwork into the masked AppIcon.png
Info.plist          bundle metadata (LSUIElement = true → no Dock icon)
build.sh            build, icon generation, signing and installation
```
