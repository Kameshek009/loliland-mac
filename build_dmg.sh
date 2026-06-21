#!/bin/bash
# Builds a pretty LoliLand.dmg: app on the left, Applications shortcut on the
# right, custom branded background with an arrow. Apple Silicon.
set -e

SRC_DIR="$HOME/loliland-launcher"
APP="$SRC_DIR/LoliLand.app"
BG="$SRC_DIR/dmg-bg.png"
README="$SRC_DIR/Прочти меня.txt"
VOL="LoliLand"
OUT="$SRC_DIR/LoliLand.dmg"
STAGE="$SRC_DIR/.dmg-stage"
RW="$SRC_DIR/.dmg-rw.dmg"

[ -d "$APP" ] || { echo "missing $APP"; exit 1; }

echo "Staging…"
rm -rf "$STAGE" "$RW" "$OUT"
mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/LoliLand.app"
cp "$BG" "$STAGE/.background/bg.png"
[ -f "$README" ] && cp "$README" "$STAGE/Прочти меня.txt"
ln -s /Applications "$STAGE/Applications"

# Size the RW image with headroom over the app payload
SIZE_MB=$(( $(du -sm "$STAGE" | cut -f1) + 60 ))
echo "Creating ${SIZE_MB}MB read-write image…"
hdiutil create -srcfolder "$STAGE" -volname "$VOL" -fs HFS+ \
    -format UDRW -size ${SIZE_MB}m "$RW" >/dev/null

echo "Mounting…"
DEV=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | egrep '^/dev/' | head -1 | awk '{print $1}')
MNT="/Volumes/$VOL"
sleep 2

echo "Applying Finder layout…"
osascript <<APPLESCRIPT || echo "(Finder styling skipped — automation not permitted)"
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 520}
    set vopts to the icon view options of container window
    set arrangement of vopts to not arranged
    set icon size of vopts to 110
    set background picture of vopts to file ".background:bg.png"
    set position of item "LoliLand.app" of container window to {160, 180}
    set position of item "Applications" of container window to {480, 180}
    set position of item "Прочти меня.txt" of container window to {320, 320}
    close
    open
    update without registering applications
    delay 1
  end tell
end tell
APPLESCRIPT

sync
echo "Detaching…"
hdiutil detach "$DEV" >/dev/null 2>&1 || hdiutil detach "$DEV" -force >/dev/null 2>&1

echo "Converting to compressed DMG…"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
rm -rf "$RW" "$STAGE"

echo "Done: $OUT"
ls -lah "$OUT"