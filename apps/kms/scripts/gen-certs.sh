#!/usr/bin/env bash
# Generates CA, KMS server cert, and mTLS client certs using OpenSSL.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
OUT="${1:-$SCRIPT_DIR/../certs}"
DAYS="${DAYS:-825}"
KMS_HOST_ADDR="${KMS_HOST_ADDR:-vault-kms.vpn.internal}"
KMS_VPN_IP="${KMS_VPN_IP:-}"

if [[ -f "$OUT/ca.crt" && "${FORCE:-0}" != 1 ]]; then
  echo "certs exist in $OUT (delete, or FORCE=1 to regenerate)"
  exit 0
fi

mkdir -p "$OUT"
cd "$OUT"

new_ca() {            # new_ca <name> <subject>
  local name=$1 subj=$2
  openssl genrsa -out "$name.key" 2048 2>/dev/null
  openssl req -new -key "$name.key" -subj "$subj" -out "$name.csr" 2>/dev/null
  printf '%b\n' "basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash" > "$name.ext"
  openssl x509 -req -in "$name.csr" -signkey "$name.key" -sha256 -days "$DAYS" \
    -extfile "$name.ext" -out "$name.crt" 2>/dev/null
  rm -f "$name.csr" "$name.ext"
}

issue() {             # issue <name> <CN> <ca-name> <extensions>
  local name=$1 cn=$2 ca=$3 ext=$4
  openssl genrsa -out "$name.key" 2048 2>/dev/null
  openssl req -new -key "$name.key" -subj "/CN=$cn" -out "$name.csr" 2>/dev/null
  printf '%b\n' "$ext" > "$name.ext"
  openssl x509 -req -in "$name.csr" -CA "$ca.crt" -CAkey "$ca.key" -CAcreateserial \
    -sha256 -days "$DAYS" -extfile "$name.ext" -out "$name.crt" 2>/dev/null
  rm -f "$name.csr" "$name.ext"
}

SAN="DNS:vault-kms,DNS:${KMS_HOST_ADDR},DNS:host.docker.internal,DNS:localhost,IP:127.0.0.1"
if [[ -n "$KMS_VPN_IP" ]]; then
  SAN="${SAN},IP:${KMS_VPN_IP}"
fi

SERVER_EXT="basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=${SAN}"

CLIENT_EXT="basicConstraints=CA:FALSE
keyUsage=digitalSignature
extendedKeyUsage=clientAuth"

echo "==> KMS CA"
new_ca ca "/CN=vault-kms-ca"

echo "==> KMS server certificate"
issue kms vault-kms ca "$SERVER_EXT"

echo "==> mTLS client certificates"
for client in kms-admin vault-kms-client; do
  echo "    $client (CN=$client)"
  issue "$client" "$client" ca "$CLIENT_EXT"
done

chmod 600 ./*.key
chmod 644 ./*.crt
rm -f ./*.srl

echo
echo "==> Verifying chains"
openssl verify -CAfile ca.crt kms.crt
for client in kms-admin vault-kms-client; do
  openssl verify -CAfile ca.crt "$client.crt"
done
echo "Certificates written to: $OUT"