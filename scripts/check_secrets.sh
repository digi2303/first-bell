#!/bin/zsh
set -euo pipefail
cd "${1:-${0:A:h}/..}"
folder="${FIRSTBELL_SIGNING:-$HOME/First Bell Signing}"
found=0
report() { print -u2 "$1"; found=1 }
commits=(${(f)"$(git rev-list --all)"})
names=$(git log --all --pretty=format: --name-only --diff-filter=A)
if grep -qE '\.(p12|pem|key|cer|private|dmg)$|\.keychain' <<< "$names"; then report "A key, a certificate or a DMG is in the history."; fi
for secret in "$folder/password.private" "$folder/update-key.private"; do
  [[ -s "$secret" ]] || { report "$secret is missing, so it could not be checked."; continue }
  if git grep -qF -f "$secret" $commits; then report "The content of ${secret:t} is in the history."; fi
done
if git grep -qE -e '-----BEGIN [A-Z ]*PRIVATE KEY' $commits -- ':!scripts/check_secrets.sh'; then report "A private key is in the history."; fi
(( found == 0 )) && print "No keys or passwords in the repository."
exit $found
