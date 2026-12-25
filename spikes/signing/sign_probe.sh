#!/bin/zsh
set -euo pipefail
app="$1"
here="${0:A:h}"
keychain="$here/output/probe.keychain-db"
security unlock-keychain -p "$(cat "$here/output/password.private")" "$keychain"
identity=$(/usr/bin/openssl x509 -in "$here/output/probe.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
codesign --force --sign "$identity" --keychain "$keychain" --timestamp=none \
  --entitlements "$here/../probe/Widget/Widget.entitlements" "$app/Contents/PlugIns/BellProbeWidget.appex"
for library in "$app"/Contents/MacOS/*.dylib(N) "$app"/Contents/PlugIns/*/Contents/MacOS/*.dylib(N); do
  codesign --force --sign "$identity" --keychain "$keychain" --timestamp=none "$library"
done
codesign --force --sign "$identity" --keychain "$keychain" --timestamp=none \
  --entitlements "$here/../probe/Widget/Widget.entitlements" "$app/Contents/PlugIns/BellProbeWidget.appex"
codesign --force --sign "$identity" --keychain "$keychain" --timestamp=none "$app"
codesign --verify --deep --strict "$app"
codesign -d -r- "$app" 2>/dev/null
