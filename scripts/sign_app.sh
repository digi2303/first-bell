#!/bin/zsh
set -euo pipefail
app="$1"
here="${0:A:h}"
folder="${FIRSTBELL_SIGNING:-$HOME/First Bell Signing}"
keychain="$folder/signing.keychain-db"
security unlock-keychain -p "$(cat "$folder/password.private")" "$keychain"
identity=$(/usr/bin/openssl x509 -in "$folder/certificate.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
sign() { codesign --force --sign "$identity" --keychain "$keychain" --timestamp=none "$@" }
sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
sign "$sparkle/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/XPCServices/Downloader.xpc"
sign "$sparkle/Autoupdate"
sign "$sparkle/Updater.app"
for library in "$app"/Contents/MacOS/*.dylib(N) "$app"/Contents/PlugIns/*/Contents/MacOS/*.dylib(N) "$app"/Contents/Frameworks/*(N); do
  sign "$library"
done
sign --entitlements "$here/../Widget/Widget.entitlements" "$app/Contents/PlugIns/FirstBellWidget.appex"
sign "$app"
security lock-keychain "$keychain"
codesign --verify --deep --strict "$app"
requirement=$(codesign -d -r- "$app" 2>/dev/null)
expected="designated => identifier \"com.digi.firstbell\" and certificate leaf = H\"${identity:l}\""
if [[ "$requirement" != "$expected" ]]; then
  print -u2 "The signature does not match the one of earlier versions: $requirement"
  exit 1
fi
