#!/bin/zsh
set -euo pipefail
configuration="${1:-Debug}"
here="${0:A:h}"
keychain="$here/output/probe.keychain-db"
target=~/Applications/"First Bell.app"
built=$(ls -td ~/Library/Developer/Xcode/DerivedData/FirstBell-*/Build/Products/"$configuration"/"First Bell.app" | head -1)
[[ -e "$target" ]] && rm -rf "$target"
ditto --noextattr --norsrc "$built" "$target"
security unlock-keychain -p "$(cat "$here/output/password.private")" "$keychain"
identity=$(/usr/bin/openssl x509 -in "$here/output/probe.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
for library in "$target"/Contents/MacOS/*.dylib(N) "$target"/Contents/Frameworks/*(N); do
  codesign --force --sign "$identity" --keychain "$keychain" --timestamp=none "$library"
done
codesign --force --sign "$identity" --keychain "$keychain" --timestamp=none "$target"
codesign --verify --deep --strict "$target"
touch "$target"
codesign -d -r- "$target" 2>/dev/null
