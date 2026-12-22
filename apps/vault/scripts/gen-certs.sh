#!/usr/bin/env bash
# Generates CA, Vault server TLS cert, KMS client cert (if missing), and agent certs.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
OUT="${1:-$SCRIPT_DIR/../certs}"
MANIFEST="${CERT_AUTH_MANIFEST:-$SCRIPT_DIR/../cert-auth.manifest}"
DAYS="${DAYS:-825}"
VAULT_IP="${VAULT_IP:-172.55.0.10}"

if [[ -f "$OUT/ca.crt" && "${FORCE:-0}" != 1 ]]; then
  echo "certs exist in $OUT (delete, or FORCE=1 to regenerate)"
  exit 0
fi

if [[ ! -f "$MANIFEST" ]]; then
  echo "ERROR: manifest not found: $MANIFEST" >&2
  exit 1
fi

mkdir -p "$OUT"
cd "$OUT"

# Remove accidental directories Docker creates when a bind-mounted cert file was missing.
for path in ca.crt ca.key server.crt server.key kms-client.crt kms-client.key kms-ca.crt; do
  if [[ -d "$path" ]]; then
    echo "Removing accidental directory at $OUT/$path"
    rmdir "$path" 2>/dev/null || rm -rf "$path"
  fi
done

new_ca() {
  local name=$1 subj=$2
  openssl genrsa -out "$name.key" 2048 2>/dev/null
  openssl req -new -key "$name.key" -subj "$subj" -out "$name.csr"
  printf '%b\n' "basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash" > "$name.ext"
  openssl x509 -req -in "$name.csr" -signkey "$name.key" -sha256 -days "$DAYS" \
    -extfile "$name.ext" -out "$name.crt" 2>/dev/null
  rm -f "$name.csr" "$name.ext"
}

issue() {
  local name=$1 cn=$2 ca=$3 ext=$4
  if [[ -d "$name.crt" ]]; then
    echo "Removing accidental directory at $OUT/$name.crt"
    rmdir "$name.crt" 2>/dev/null || rm -rf "$name.crt"
  fi
  if [[ -d "$name.key" ]]; then
    echo "Removing accidental directory at $OUT/$name.key"
    rmdir "$name.key" 2>/dev/null || rm -rf "$name.key"
  fi

  openssl genrsa -out "$name.key" 2048 2>/dev/null
  openssl req -new -key "$name.key" -subj "/CN=$cn" -out "$name.csr"
  printf '%b\n' "$ext" > "$name.ext"
  openssl x509 -req -in "$name.csr" -CA "$ca.crt" -CAkey "$ca.key" -CAcreateserial \
    -sha256 -days "$DAYS" -extfile "$name.ext" -out "$name.crt" 2>/dev/null
  rm -f "$name.csr" "$name.ext"
}

parse_manifest() {
  tr -d '\r' < "$MANIFEST" | awk '
    {
      sub(/[[:space:]]*#.*/, "")
      gsub(/^[[:space:]]+|[[:space:]]+$/, "")
      if (length($0) == 0) next
      print $0
    }
  '
}

SERVER_EXT="basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:vault,DNS:vault.test.lan,DNS:localhost,IP:127.0.0.1,IP:${VAULT_IP}"

CLIENT_EXT="basicConstraints=CA:FALSE
keyUsage=digitalSignature
extendedKeyUsage=clientAuth"

echo "==> Trusted CA"
new_ca ca "/CN=vault-local-ca"

echo "==> Vault server certificate"
issue server vault ca "$SERVER_EXT"

echo "==> Agent client certificates (cert-auth.manifest)"
while read -r auth file cn _policy; do
  [[ -z "${auth:-}" || -z "${file:-}" || -z "${cn:-}" ]] && continue
  echo "    $file (CN=$cn, auth=$auth)"
  issue "$file" "$cn" ca "$CLIENT_EXT"
done < <(parse_manifest)

chmod 600 ca.key server.key
while read -r auth file _cn _policy; do
  [[ -z "${auth:-}" || -z "${file:-}" ]] && continue
  [[ -f "$file.key" ]] && chmod 600 "$file.key"
done < <(parse_manifest)
chmod 644 ./*.crt
rm -f ./*.srl

echo
echo "==> Verifying chains"
openssl verify -CAfile ca.crt server.crt
while read -r auth file _cn _policy; do
  [[ -z "${auth:-}" || -z "${file:-}" ]] && continue
  openssl verify -CAfile ca.crt "$file.crt"
done < <(parse_manifest)

echo
echo "Certificates written to: $(pwd)"
echo "NOTE: Copy your KMS CA/client certs to kms-ca.crt, kms-client.crt, kms-client.key (or replace the server mounts) if your KMS uses a separate CA."