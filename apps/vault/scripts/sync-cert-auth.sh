#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
MANIFEST="${CERT_AUTH_MANIFEST:-$SCRIPT_DIR/../cert-auth.manifest}"
: "${VAULT_TOKEN:?Set VAULT_TOKEN (admin/root)}"
docker ps --format '{{.Names}}' | grep -qx vault || { echo "vault not running" >&2; exit 1; }

vx() {
  docker exec -i \
    -e VAULT_ADDR="https://127.0.0.1:8200" \
    -e VAULT_CACERT="/vault/certs/ca.crt" \
    -e VAULT_TOKEN="$VAULT_TOKEN" \
    vault vault "$@"
}
vx token lookup >/dev/null

while read -r auth file cn policy; do
  [[ -z "${auth:-}" || "$auth" == \#* ]] && continue
  vx policy write "$policy" "/policies/$policy.hcl"
  vx write "auth/cert/certs/$auth" display_name="$auth" policies="$policy" \
    allowed_common_names="$cn" certificate=@/vault/certs/"$file".crt ttl=1h
done < "$MANIFEST"

docker restart vault-agent >/dev/null