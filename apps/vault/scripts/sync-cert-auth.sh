#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MANIFEST="${CERT_AUTH_MANIFEST:-$ROOT_DIR/cert-auth.manifest}"
POLICY_DIR="${POLICY_DIR:-$ROOT_DIR/policies}"
: "${VAULT_TOKEN:?Set VAULT_TOKEN}"

docker exec vault true 2>/dev/null || { echo "vault not running" >&2; exit 1; }

vx() {
  docker exec -i \
    -e VAULT_ADDR="https://127.0.0.1:8200" \
    -e VAULT_CACERT="/vault/certs/ca.crt" \
    -e VAULT_TOKEN="$VAULT_TOKEN" \
    vault vault "$@"
}

vx token lookup >/dev/null

synced=0
while IFS= read -r raw_line || [[ -n "$raw_line" ]]; do
  line="${raw_line%%#*}"
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%"${line##*[![:space:]]}"}"
  [[ -z "$line" ]] && continue

  read -r role cn policy rest <<<"$line"
  if [[ -z "${role:-}" || -z "${cn:-}" || -z "${policy:-}" || -n "${rest:-}" ]]; then
    echo "invalid manifest row: $raw_line" >&2
    exit 1
  fi

  policy_file="$POLICY_DIR/$policy.hcl"
  [[ -f "$policy_file" ]] || { echo "missing policy: $policy_file" >&2; exit 1; }

  vx policy write "$policy" - <"$policy_file"
  vx write "auth/cert/certs/$role" \
    display_name="$role" \
    policies="$policy" \
    allowed_common_names="$cn" \
    certificate=@/vault/certs/ca.crt \
    ttl=1h
  echo "synced $role ($cn -> $policy)"
  synced=1
done <"$MANIFEST"

[[ "$synced" -eq 1 ]] && docker restart vault-agent >/dev/null