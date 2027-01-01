# Notely

Lekka, natywna aplikacja menu-bar dla macOS (Swift + AppKit + WebKit, bez zależności).
Kliknięcie ikony ✦ na pasku menu pokazuje skonfigurowany plik HTML w przezroczystym popoverze.

## Build i instalacja

```bash
./build.sh               # build + podpis ad-hoc + instalacja do /Applications/Notely.app + uruchomienie
./build.sh --no-install  # tylko ./build/Notely.app
./build.sh --universal   # arm64 + x86_64
```

## Obsługa

- **Lewy klik** – otwiera/zamyka popover (Esc, ⌘W lub kliknięcie poza oknem zamyka).
- **Prawy klik / ⌃-klik** – menu: Odśwież HTML (⌘R), Otwórz plik HTML w edytorze, Pokaż w Finderze,
  Wybierz plik HTML…, Uruchamiaj przy starcie, Zakończ (⌘Q).
- Kliknięcie w badge z ID modelu kopiuje ID do schowka.

## Plik HTML

Domyślnie: `~/Developer/Notely/Resources/cheatsheet.html` (edycja jest widoczna po ponownym otwarciu popovera).
Jeśli plik nie istnieje, tworzony jest z kopii w `Notely.app/Contents/Resources/`.

Zmiana ścieżki:

```bash
defaults write pl.solow.Notely htmlPath "~/inny/plik.html"
defaults write pl.solow.Notely editorBundleID com.microsoft.VSCode   # opcjonalnie: edytor
```

lub przez menu **Wybierz plik HTML…**, albo zmienną środowiskową `NOTELY_HTML`.

W HTML dostępny jest natywny most do schowka:
`window.webkit.messageHandlers.copy.postMessage("tekst")`, a `<html>` ma klasę `native`.
