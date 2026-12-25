#!/bin/zsh
set -euo pipefail
dmg="$1"
notes="$2"
prefix="$3"
website="$4"
tools="$5"
result="$6"
folder="${FIRSTBELL_SIGNING:-$HOME/First Bell Signing}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$dmg" "$work/"
cp "$notes" "$work/${dmg:t:r}.md"
"$tools/generate_appcast" --ed-key-file "$folder/update-key.private" --download-url-prefix "$prefix" \
  --embed-release-notes --link "$website" -o "$work/appcast.xml" "$work"
grep -q 'sparkle:edSignature' "$work/appcast.xml" || { print -u2 "The feed has no signature."; exit 1 }
cp "$work/appcast.xml" "$result"
