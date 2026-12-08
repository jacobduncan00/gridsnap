#!/usr/bin/env bash
# One-time: creates a self-signed code-signing identity in its own keychain (~/.gridsnap/signing.keychain-db),
# so rebuilds keep the SAME code identity and macOS keeps your Accessibility grant.
# Does not touch your login keychain. Undo with: rm -rf ~/.gridsnap
set -euo pipefail
DIR="$HOME/.gridsnap"; KC="$DIR/signing.keychain-db"; NAME="GridSnap Local Signing"
[[ -f "$KC" ]] && { echo "Already set up: $KC"; exit 0; }
mkdir -p "$DIR"; chmod 700 "$DIR"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -days 3650 \
  -subj "/CN=$NAME" \
  -addext "basicConstraints=critical,CA:false" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null
openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout pass:gridsnap \
  -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1 2>/dev/null
security create-keychain -p "" "$KC"
security set-keychain-settings "$KC"            # never auto-lock
security unlock-keychain -p "" "$KC"
security import "$TMP/id.p12" -k "$KC" -P gridsnap -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "" "$KC" >/dev/null
echo "Created signing identity '$NAME' in $KC"
