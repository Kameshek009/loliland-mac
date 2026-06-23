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
- 🩹 **Removes the dead CEF window at the source.** LoliLand's `launcher.jar`
  builds a Swing frame hosting JCEF/Chromium, which can't get a GL context on
  Apple Silicon — so it throws and the launcher aborts with `START_ERROR`. The
  build ([`patch/PatchFrame.java`](patch/PatchFrame.java)) rewrites
  `LauncherFrame.start()` to take the launcher's **own** null-frame fallback
  (every `getMainFrame()` consumer already null-checks): no JFrame, no CEF, no
  error. The backend then runs **fully headless** (`-Djava.awt.headless=true`) —
  no hidden window, no javaagent, no Dock-icon hacks.
- 🎮 Click **Play** → the launcher hands off to the game (its own native
  arm64 runtime) and this window closes itself.
- 🔗 External links open in your default browser.

## Build

Requirements: macOS 11+ on Apple Silicon, **Command Line Tools** (`xcode-select
--install`) and a **JDK 17** (e.g. [Liberica](https://bell-sw.com/)).

```sh
# 1. Get launcher.jar from your LoliLand install, e.g.:
#    ~/.../AppData/Roaming/.loliland/launcher.jar
# 2. Build the .app (patches launcher.jar, links the JRE, icon, DMG background):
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
| [`patch/PatchFrame.java`](patch/PatchFrame.java) | Build-time jar patch: routes `LauncherFrame.start()` to the null-frame fallback so no JCEF window is created |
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
