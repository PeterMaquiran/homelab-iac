#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
SHARES=${RECOVERY_SHARES:-5}
THRESH=${RECOVERY_THRESHOLD:-3}

VAULT_EXEC=(
  docker exec
  -e VAULT_ADDR="https://127.0.0.1:8200"
  -e VAULT_CACERT="/vault/certs/ca.crt"
)

if ! docker ps --format '{{.Names}}' | grep -qx vault; then
  echo "ERROR: vault container is not running. Run: make up" >&2
  exit 1
fi

up() {
  local rc _
  for _ in $(seq 1 60); do
    rc=0
    "${VAULT_EXEC[@]}" vault vault status >/dev/null 2>&1 || rc=$?
    [[ $rc -eq 0 || $rc -eq 2 ]] && return 0
    sleep 2
  done
  return 1
}
up || {
  echo "ERROR: vault not responding (verify WireGuard, KMS unseal, and 'make seal-token')." >&2
  exit 1
}

st=$("${VAULT_EXEC[@]}" vault vault status -format=json 2>/dev/null || true)
if grep -Eq '"initialized": *true' <<<"$st"; then
  echo "Vault is already initialized."
  exit 1
fi

OUT=$("${VAULT_EXEC[@]}" vault vault operator init -recovery-shares="$SHARES" -recovery-threshold="$THRESH")
ROOT=$(sed -n 's/^Initial Root Token: //p' <<<"$OUT")

printf '\n'
printf '%s\n' "$OUT" | grep -E '^(Recovery Key [0-9]+:|Initial Root Token:)'
printf '\n'
echo "SAVE THESE NOW (shown once, not stored)."
read -rp "Press ENTER once saved (screen will be cleared) " _
printf '\033c'

vx() { "${VAULT_EXEC[@]}" -i -e VAULT_TOKEN="$ROOT" vault vault "$@"; }

for _ in $(seq 1 30); do
  rc=0
  "${VAULT_EXEC[@]}" vault vault status >/dev/null 2>&1 || rc=$?
  [[ $rc -eq 0 ]] && break
  sleep 2
done

vx secrets list 2>/dev/null | grep -q '^secret/' || vx secrets enable -path=secret -version=2 kv
vx secrets list 2>/dev/null | grep -q '^k8s/'    || vx secrets enable -path=k8s -version=2 kv
vx auth list 2>/dev/null | grep -q '^cert/' || vx auth enable cert

echo "sync-cert-auth $SCRIPT_DIR"
if [ -f "$SCRIPT_DIR/sync-cert-auth.sh" ]; then
  echo "sync-cert-auth $SCRIPT_DIR"
  VAULT_TOKEN="$ROOT" bash "$SCRIPT_DIR/sync-cert-auth.sh"
fi

vx policy write seeder - <<'EOF'
path "secret/data/*"     { capabilities = ["create", "read", "update"] }
path "secret/metadata/*" { capabilities = ["read", "list"] }
path "sys/policies/acl/shared-agent" { capabilities = ["create", "read", "update"] }
EOF

SEED=$(vx token create -orphan -policy=seeder -ttl=24h -format=json \
  | tr -d ' \n' | sed -n 's/.*"client_token":"\([^"]*\)".*/\1/p')
echo
echo "Seeder token (24h): $SEED"
echo
read -rp "Revoke the root token now? [Y/n] " a
if [[ ${a:-Y} =~ ^[Yy] ]]; then
  vx token revoke -self >/dev/null && echo "root token revoked"
fi
read -rp "Press ENTER to clear the screen " _
printf '\033c'