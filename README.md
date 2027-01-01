# Notely

A lightweight, native macOS menu bar app (Swift + AppKit + WebKit, no dependencies).
Clicking the ✦ icon in the menu bar opens a configurable HTML file in a translucent popover.

## Install

Download the latest release from [**GitHub Releases**](https://github.com/solowiejmaciej/Notely/releases/latest):

1. Open **`Notely-1.0.0-macOS.dmg`** (universal binary for Apple Silicon & Intel).
2. Drag **Notely** into **Applications**.
3. Launch **Notely** from `/Applications`.

> **Note:** Notely is ad-hoc signed (not notarized with an Apple Developer ID). On first launch, macOS Gatekeeper may show a warning:
> - **Right-click** `Notely.app` → **Open** → **Open**, or run:
>   ```bash
>   xattr -dr com.apple.quarantine /Applications/Notely.app
>   ```
> - On macOS Sequoia / Tahoe you can also allow it under **System Settings → Privacy & Security → Open Anyway**.

## Build from source

```bash
./build.sh               # build + generate icon + ad-hoc sign + install to /Applications/Notely.app + launch
./build.sh --no-install  # build only, into ./build/Notely.app
./build.sh --universal   # arm64 + x86_64
./test.sh                # compile & run automated self-test (writes dark/light snapshots to build/selftest/)
./scripts/package.sh     # build universal DMG, ZIP and SHA256SUMS.txt in build/release/
```

Requirements: macOS 13+, Xcode Command Line Tools (`swiftc`, `iconutil`, `codesign`).

## Usage

- **Left click** – toggles the popover (`Esc`, `⌘W` or clicking outside closes it).
- **Right click / ⌃-click** – menu: Reload HTML (`⌘R`), Open HTML File in Editor (`⌘E`), Show File in Finder,
  Choose HTML File…, Launch at Login, Quit Notely (`⌘Q`).
- Clicking a model ID badge copies the ID to the clipboard.

## HTML file

On first launch, Notely creates its starter HTML file from the copy bundled in `Notely.app/Contents/Resources/`:

- `~/Developer/Notely/Resources/cheatsheet.html` if that file already exists (development checkout)
- otherwise `~/Library/Application Support/Notely/cheatsheet.html`

Edits show up automatically the next time the popover opens, or immediately after pressing `⌘R`.

Changing the path:

```bash
defaults write pl.solow.Notely htmlPath "~/path/to/file.html"
defaults write pl.solow.Notely editorBundleID com.microsoft.VSCode   # optional: preferred editor
```

You can also use the **Choose HTML File…** menu item, or set the `NOTELY_HTML` environment variable.

Inside the page a native clipboard bridge is available:
`window.webkit.messageHandlers.copy.postMessage("text")`, and `<html>` gets the `native` class.

## Project layout

```
Sources/            Swift sources (main.swift, AppDelegate.swift, Config.swift, SelfTest.swift)
Resources/          cheatsheet.html (default page) and AppIcon.png (1024×1024 masked icon)
artwork/            full-bleed icon artwork (input for scripts/mask-icon.swift)
scripts/            mask-icon.swift (icon masking) and package.sh (DMG/ZIP release packaging)
Info.plist          bundle metadata (LSUIElement = true → no Dock icon)
build.sh            build, icon generation, signing and installation
test.sh             automated self-test runner
```
