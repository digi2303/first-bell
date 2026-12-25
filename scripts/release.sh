#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
setting() { sed -n "s/^$1 = //p" Config/FirstBell.xcconfig }
version=$(setting MARKETING_VERSION)
build=$(setting CURRENT_PROJECT_VERSION)
source=https://github.com/digi2303/first-bell
website=https://digi2303.github.io/first-bell/
notes="notes/$version.md"
cache=~/Library/Caches/FirstBellRelease
output="$cache/$version"
stop() { print -u2 "$1"; exit 1 }

[[ -z "$(git status --porcelain)" ]] || stop "Commit your changes first."
[[ -f "$notes" ]] || stop "Write $notes first. People see it in the update window."
git rev-parse -q --verify "refs/tags/v$version" >/dev/null && stop "Version $version already exists. Raise both numbers in Config/FirstBell.xcconfig."
if [[ -f site/appcast.xml ]]; then
  last=$(sed -n 's/.*<sparkle:version>\([0-9]*\)<.*/\1/p' site/appcast.xml | sort -n | tail -1)
  (( build > last )) || stop "CURRENT_PROJECT_VERSION must be higher than $last."
fi
scripts/check_secrets.sh

print "Testing"
mkdir -p "$cache"
swift test --package-path BellKit --scratch-path "$cache/package" > "$cache/package-tests.log" 2>&1 &
packageTests=$!
xcodebuild test -quiet -project FirstBell.xcodeproj -scheme FirstBell -destination 'platform=macOS' \
  -derivedDataPath "$cache/build" > "$cache/app-tests.log" 2>&1 || stop "The app tests failed, see $cache/app-tests.log"
wait $packageTests || stop "The package tests failed, see $cache/package-tests.log"

print "Building"
xcodebuild build -quiet -project FirstBell.xcodeproj -scheme "FirstBell Release" -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$cache/build"
rm -rf "$output"
mkdir -p "$output"
app="$output/First Bell.app"
ditto --noextattr --norsrc "$cache/build/Build/Products/Release/First Bell.app" "$app"
[[ "$(lipo -archs "$app/Contents/MacOS/First Bell")" == *arm64* && "$(lipo -archs "$app/Contents/MacOS/First Bell")" == *x86_64* ]] || stop "The app is not universal."

print "Signing and packing"
scripts/sign_app.sh "$app"
scripts/make_dmg.sh "$app" "$output/First-Bell-$version.dmg"
cp "$output/First-Bell-$version.dmg" "$output/First-Bell.dmg"
scripts/make_feed.sh "$output/First-Bell-$version.dmg" "$notes" "$source/releases/download/v$version/" "$website" \
  "$cache/build/SourcePackages/artifacts/sparkle/Sparkle/bin" "$output/appcast.xml"

cat <<NEXT

Version $version is ready in $output
Nothing is published yet. RELEASING.md has the next steps.
NEXT
