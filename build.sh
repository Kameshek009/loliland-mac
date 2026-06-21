#!/bin/bash
# Builds LoliLand.app — a native macOS (Apple Silicon) window (WKWebView) that
# starts the LoliLand launcher.jar backend on a bundled arm64 JRE and shows the
# web UI in its own window (no browser tab, no Wine).
#
# Usage:  ./build.sh /path/to/launcher.jar
#         (or place launcher.jar next to this script and run ./build.sh)
#
# Requirements: macOS + Command Line Tools (swiftc) + a JDK 17 (for javac/jlink).
set -e

HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/LoliLand.app"
LAUNCHER_JAR="${1:-$HERE/launcher.jar}"
DEST="${2:-}"   # optional: also copy the finished .app here (e.g. /Applications)

# --- toolchains ---------------------------------------------------------------
# Swift via standalone Command Line Tools (no Xcode license needed).
CLT=/Library/Developer/CommandLineTools
SWIFTC="$CLT/usr/bin/swiftc"; [ -x "$SWIFTC" ] || SWIFTC="$(xcrun --find swiftc)"
SDK="$(DEVELOPER_DIR="$CLT" xcrun --show-sdk-path)"
swiftc_clt() { DEVELOPER_DIR="$CLT" "$SWIFTC" -sdk "$SDK" "$@"; }

# JDK 17 for building the agent + jlink runtime.
JDK="${JAVA_HOME:-$(/usr/libexec/java_home -v 17 2>/dev/null)}"
[ -x "$JDK/bin/javac" ] || { echo "Need a JDK 17 — install one or set JAVA_HOME."; exit 1; }

[ -f "$LAUNCHER_JAR" ] || { echo "launcher.jar not found at: $LAUNCHER_JAR
Pass it explicitly:  ./build.sh /path/to/launcher.jar"; exit 1; }

# --- 1. window-hiding agent ----------------------------------------------------
echo "Building agent…"
"$JDK/bin/javac" -d "$HERE/agent" "$HERE/agent/llhide/Agent.java"
"$JDK/bin/jar" cfm "$HERE/llhide-agent.jar" "$HERE/agent/MANIFEST.MF" -C "$HERE/agent" llhide
rm -f "$HERE"/agent/llhide/*.class

# --- 2. compact arm64 JRE (cached) --------------------------------------------
if [ ! -x "$HERE/jre/bin/java" ]; then
  echo "Linking JRE (jlink)…"
  MODS=$("$JDK/bin/java" --list-modules | sed 's/@.*//' | paste -sd, -)
  rm -rf "$HERE/jre"
  "$JDK/bin/jlink" --add-modules "$MODS" --strip-debug --no-header-files \
      --no-man-pages --compress=2 --output "$HERE/jre"
fi

# --- 3. app icon from the launcher's own logo ---------------------------------
if [ ! -f "$HERE/AppIcon.icns" ]; then
  echo "Building icon…"
  TMP="$(mktemp -d)"
  if unzip -o -j "$LAUNCHER_JAR" "assets/LoliLand.png" -d "$TMP" >/dev/null 2>&1; then
    ISET="$TMP/AppIcon.iconset"; mkdir "$ISET"
    for s in 16 32 128 256 512; do
      sips -z $s $s "$TMP/LoliLand.png" --out "$ISET/icon_${s}x${s}.png" >/dev/null
      sips -z $((s*2)) $((s*2)) "$TMP/LoliLand.png" --out "$ISET/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ISET" -o "$HERE/AppIcon.icns"
  fi
  rm -rf "$TMP"
fi

# --- 4. DMG background image ---------------------------------------------------
if [ ! -f "$HERE/dmg-bg.png" ]; then
  echo "Rendering DMG background…"
  swiftc_clt "$HERE/render_bg.swift" -o "$HERE/.render_bg" -framework Cocoa
  ( cd "$HERE" && ./.render_bg "$HERE/dmg-bg.png" )
  rm -f "$HERE/.render_bg"
fi

# --- 5. compile + assemble the .app -------------------------------------------
echo "Compiling app…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc_clt -O "$HERE/main.swift" -o "$APP/Contents/MacOS/LoliLand" \
    -framework Cocoa -framework WebKit

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
 "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>LoliLand</string>
  <key>CFBundleDisplayName</key><string>LoliLand</string>
  <key>CFBundleIdentifier</key><string>com.loliland.launcher</string>
  <key>CFBundleVersion</key><string>1.0</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleExecutable</key><string>LoliLand</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppTransportSecurity</key>
  <dict>
    <key>NSAllowsLocalNetworking</key><true/>
    <key>NSAllowsArbitraryLoads</key><true/>
  </dict>
</dict>
</plist>
PLIST

cp "$HERE/llhide-agent.jar" "$APP/Contents/Resources/llhide-agent.jar"
cp "$LAUNCHER_JAR"          "$APP/Contents/Resources/launcher.jar"
cp -R "$HERE/jre"           "$APP/Contents/Resources/jre"
[ -f "$HERE/AppIcon.icns" ] && cp "$HERE/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc sign so Gatekeeper/WebKit launch it locally (NOT notarized).
codesign --force --deep --sign - "$APP" 2>/dev/null || true

echo "Built: $APP"
if [ -n "$DEST" ]; then
  rm -rf "$DEST/LoliLand.app"; cp -R "$APP" "$DEST/"; echo "Copied to: $DEST/LoliLand.app"
fi
