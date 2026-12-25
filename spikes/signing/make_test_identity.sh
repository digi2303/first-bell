#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/output"
name="First Bell Probe Test"
umask 077
password=$(/usr/bin/openssl rand -hex 16)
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
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config request.cnf -keyout probe.key -out probe.pem 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey probe.key -in probe.pem -name "$name" -out probe.p12 -passout "pass:$password"
security create-keychain -p "$password" "$PWD/probe.keychain-db"
security set-keychain-settings "$PWD/probe.keychain-db"
security unlock-keychain -p "$password" "$PWD/probe.keychain-db"
security import probe.p12 -k "$PWD/probe.keychain-db" -P "$password" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$PWD/probe.keychain-db" >/dev/null
rm -f probe.key request.cnf
