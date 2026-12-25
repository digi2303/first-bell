#!/bin/zsh
set -euo pipefail
app="$1"
result="$2"
here="${0:A:h}"
volume="First Bell"
work=$(mktemp -d)
trap 'hdiutil detach "/Volumes/$volume" -quiet 2>/dev/null || true; rm -rf "$work"' EXIT
if [[ -e "/Volumes/$volume" ]]; then
  trap - EXIT
  print -u2 "Eject the disk named $volume first."
  exit 1
fi
mkdir -p "$work/content/.background"
ditto "$app" "$work/content/First Bell.app"
ln -s /Applications "$work/content/Applications"
cp "$here/dmg/background.tiff" "$work/content/.background/background.tiff"
hdiutil create -quiet -volname "$volume" -srcfolder "$work/content" -fs HFS+ -format UDRW "$work/draft.dmg"
hdiutil attach -quiet -readwrite -noverify -noautoopen "$work/draft.dmg"
osascript <<'SCRIPT'
with timeout of 60 seconds
  tell application "Finder"
    tell disk "First Bell"
      open
      set theWindow to container window
      set current view of theWindow to icon view
      set toolbar visible of theWindow to false
      set statusbar visible of theWindow to false
      set bounds of theWindow to {200, 120, 840, 676}
      set theOptions to icon view options of theWindow
      set arrangement of theOptions to not arranged
      set icon size of theOptions to 112
      set text size of theOptions to 13
      set background picture of theOptions to file ".background:background.tiff"
      set position of item "First Bell.app" of theWindow to {170, 190}
      set position of item "Applications" of theWindow to {470, 190}
      update without registering applications
      delay 2
      close
    end tell
  end tell
end timeout
SCRIPT
sync
[[ -f "/Volumes/$volume/.DS_Store" ]] || { print -u2 "Finder did not save the layout."; exit 1 }
rm -rf "/Volumes/$volume/.fseventsd"
hdiutil detach "/Volumes/$volume" -quiet
rm -f "$result"
hdiutil convert -quiet "$work/draft.dmg" -format ULMO -o "$result"
hdiutil verify -quiet "$result"
