#!/bin/zsh
set -euo pipefail
folder="${FIRSTBELL_SIGNING:-$HOME/First Bell Signing}"
name="First Bell Self Signed"
if [[ -e "$folder" ]]; then
  print -u2 "$folder already exists. A new certificate would break updates for everyone, so nothing was changed."
  exit 1
fi
umask 077
mkdir -p "$folder"
cd "$folder"
password=$(/usr/bin/openssl rand -hex 24)
print -r -- "$password" > password.private
cat > request.cnf <<CONFIG
[req]
distinguished_name = subject
x509_extensions = extensions
prompt = no
[subject]
CN = $name
[extensions]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONFIG
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config request.cnf -keyout certificate.key -out certificate.pem 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey certificate.key -in certificate.pem -name "$name" -out certificate.p12 -passout "pass:$password"
rm -f certificate.key request.cnf
security create-keychain -p "$password" "$PWD/signing.keychain-db"
security set-keychain-settings "$PWD/signing.keychain-db"
security unlock-keychain -p "$password" "$PWD/signing.keychain-db"
security import certificate.p12 -k "$PWD/signing.keychain-db" -P "$password" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$PWD/signing.keychain-db" >/dev/null
cat > make_key.swift <<'SWIFT'
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
try Data(key.rawRepresentation.base64EncodedString().utf8).write(to: URL(filePath: "update-key.private"))
try Data(key.publicKey.rawRepresentation.base64EncodedString().utf8).write(to: URL(filePath: "update-key-public.txt"))
SWIFT
xcrun swift make_key.swift
rm -f make_key.swift
chmod 600 *
print "Certificate and update key are in $folder"
print "Public update key: $(cat update-key-public.txt)"
