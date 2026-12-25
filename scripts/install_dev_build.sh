#!/bin/zsh
set -euo pipefail
configuration="${1:-Debug}"
here="${0:A:h}"
target=~/Applications/"First Bell.app"
built=$(ls -td ~/Library/Developer/Xcode/DerivedData/FirstBell-*/Build/Products/"$configuration"/"First Bell.app" | head -1)
[[ -e "$target" ]] && rm -rf "$target"
ditto --noextattr --norsrc "$built" "$target"
"$here/sign_app.sh" "$target"
touch "$target"
for copy in ~/Library/Developer/Xcode/DerivedData/FirstBell-*/Build/Products/*/"First Bell.app"/Contents/PlugIns/FirstBellWidget.appex(N); do
  pluginkit -r "$copy" 2>/dev/null || true
done
pluginkit -a "$target/Contents/PlugIns/FirstBellWidget.appex"
