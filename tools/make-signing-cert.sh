#!/bin/bash
# Creates a local self-signed code-signing certificate ("Coxicho Local Signing") in your login keychain.
# build.sh then signs with it, so macOS keeps the Microphone / Accessibility / Input Monitoring permissions
# across rebuilds instead of asking again every time. Local use only; no admin password needed.
set -euo pipefail
NAME="Coxicho Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "O certificado \"$NAME\" já existe."; exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cert.conf" <<'CONF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Coxicho Local Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -days 3650 -config "$TMP/cert.conf" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout pass:tmp 2>/dev/null
security import "$TMP/id.p12" -k "$KEYCHAIN" -P tmp -T /usr/bin/codesign >/dev/null
echo "Certificado \"$NAME\" criado. Rode ./build.sh de novo."
