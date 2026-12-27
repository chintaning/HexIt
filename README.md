# HexIt

A minimal, subtle macOS menu bar utility for storing brand color palettes and fonts, and picking `#HEX` codes anywhere on screen.

https://github.com/user-attachments/assets/e0a8529b-4b28-4fab-9452-483167ebf42e

## Features

- **Liquid Glass Floating Tray:** Borderless, non-activating squircle anchored beneath the menu bar icon (`macOS 26+` native `.glassEffect`, with `.ultraThinMaterial` fallback on `macOS 14–15`).
- **Zero-Permission Global Eyedropper (`⇧⌘C`):** Samples any pixel on screen via `NSColorSampler`, converts to sRGB for Display P3 accuracy, copies to the clipboard, and shows a brief floating toast pill.
- **Global Tray Toggle (`⌥⌘H`):** Open or dismiss the tray from anywhere via keyboard. Both global shortcuts can be customized or disabled in Settings.
- **Brand Palettes & Swatches:**
  - Group colors by brand or project in horizontally scrollable circular swatches.
  - Add colors via screen eyedropper, inline hex paste/input (`#RGB` / `#RRGGBB`), or drag-and-drop from Recent Picks and other brands.
  - Hover any swatch to inspect its `#HEX` and optional label; right-click to copy as `Hex`, `RGB`, `HSL`, `SwiftUI`, or `CSS`, edit the hex or label, add to another brand, or remove.
  - Export an entire brand as **CSS Variables**, a **SwiftUI `Color` enum**, or a **Hex List**.
- **Brand Fonts:**
  - Store font families per brand (`+` → **Add Font…**) with live `Aa` previews across installed macOS fonts or custom web font names.
  - Click to copy the font name, or right-click to copy CSS `font-family`, SwiftUI `Font.custom(...)`, or assign a role (`Display`, `Body`, `Mono`).
- **Recent Picks & Clipboard Capture:** Automatically records picked colors and (optionally) hex codes copied to your clipboard.
- **Local JSON Storage & Backup:** Saved to `~/Library/Application Support/HexIt/palettes.json`, with **Import…**, **Export…**, and **Reveal** in Settings.

## Requirements

- macOS 14.0+ (Apple Silicon `arm64` prebuilt release; Liquid Glass active on macOS 26+)
- Swift 6+ / Xcode Command Line Tools (to build from source)

## Installing from a Release

1. Download `HexIt-v1.0.0-macOS-arm64.zip` from **Releases** and unzip it.
2. Move `HexIt.app` into `/Applications`.
3. Because the release build is ad-hoc signed, on first launch either **Right-click `HexIt.app` → Open**, or clear the quarantine flag in Terminal:
   ```zsh
   xattr -dr com.apple.quarantine /Applications/HexIt.app
   ```

## Building from Source

```zsh
./scripts/build-app.sh
open build/HexIt.app
```

To run the core test suite:

```zsh
swift test
```

## License

MIT — see [LICENSE](LICENSE).
