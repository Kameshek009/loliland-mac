# LoliLand for Mac (Apple Silicon)

A native macOS launcher wrapper for **LoliLand** that runs entirely on Apple
Silicon — **no Wine, no Rosetta, no manual Java setup**.

LoliLand ships a Windows `.exe`, but its actual launcher (`launcher.jar`) is a
cross-platform Java app that serves its UI from a local web server. This project
wraps that backend in a small native **Swift + WKWebView** window, so LoliLand
looks and feels like a real Mac app instead of a Terminal script + browser tab.

> ⚠️ Unofficial, fan-made. Not affiliated with or endorsed by LoliLand.
> LoliLand's `launcher.jar`, assets and logos are **not** included here — you
> supply your own from your existing LoliLand install.

## What it does

- 🪟 Opens the launcher UI in its **own native window** (no browser chrome).
- ☕️ Bundles a compact **arm64 JRE** — nothing to install.
- 🫥 **Hides the launcher's empty CEF window.** LoliLand's `launcher.jar` always
  creates a Swing/CEF frame (and aborts if it can't), but CEF can't render on
  Apple Silicon, leaving an empty black window. A tiny `-javaagent`
  ([`agent/llhide`](agent/llhide/Agent.java)) lets the frame exist but moves it
  off-screen; `-Dapple.awt.UIElement=true` drops its Dock icon.
- 🎮 Click **Play** → the launcher hands off to the game (its own native
  arm64 runtime) and this window closes itself.
- 🔗 External links open in your default browser.

## Build

Requirements: macOS 11+ on Apple Silicon, **Command Line Tools** (`xcode-select
--install`) and a **JDK 17** (e.g. [Liberica](https://bell-sw.com/)).

```sh
# 1. Get launcher.jar from your LoliLand install, e.g.:
#    ~/.../AppData/Roaming/.loliland/launcher.jar
# 2. Build the .app (generates the agent, JRE, icon and DMG background):
./build.sh /path/to/launcher.jar

# 3. (optional) Build the styled installer DMG:
./build_dmg.sh
```

Outputs: `LoliLand.app` and `LoliLand.dmg` (both git-ignored).

## Install / run

Open `LoliLand.dmg`, drag **LoliLand** to **Applications**, launch it.

The app is **ad-hoc signed, not notarized**, so on first launch macOS may warn
about an unidentified developer. Right-click the app → **Open** → **Open**
(once), or run:

```sh
xattr -dr com.apple.quarantine /Applications/LoliLand.app
```

## How it works

| Path | Role |
|------|------|
| [`main.swift`](main.swift) | Native window; starts the backend, shows the UI, manages lifecycle |
| [`agent/llhide/Agent.java`](agent/llhide/Agent.java) | `-javaagent` that moves the launcher's empty frame off-screen |
| [`render_bg.swift`](render_bg.swift) | Renders the DMG background |
| [`build.sh`](build.sh) | Assembles the self-contained `.app` |
| [`build_dmg.sh`](build_dmg.sh) | Builds the styled `.dmg` |

On launch the app picks a writable working dir (keeping an existing install so
you don't lose your login or downloaded game), starts `launcher.jar` on the
bundled JRE, waits for `127.0.0.1:12450`, then loads the UI. Game data is stored
under `~/Library/Application Support/LoliLand`.

## License

[MIT](LICENSE) — covers the wrapper code only. LoliLand's own software and
assets are not covered and are not distributed here.
