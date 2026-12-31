#!/usr/bin/env bash
# Mint a scoped Vault token for k3s-gitops using a root/admin token.
# Prompts interactively for any missing inputs (ROLE, VAULT_TOKEN).
# Env overrides: ROLE (bootstrap|seed), TTL (default: 1h for bootstrap, 24h for seed),
#                VAULT_TOKEN, VAULT_CONTAINER, VAULT_ADDR, VAULT_CACERT, REVOKE_ROOT=1
set -euo pipefail

VAULT_CONTAINER="${VAULT_CONTAINER:-vault}"
VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
VAULT_CACERT="${VAULT_CACERT:-/vault/certs/ca.crt}"
REVOKE_ROOT="${REVOKE_ROOT:-0}"

if ! docker ps --format '{{.Names}}' | grep -qx "$VAULT_CONTAINER"; then
  echo "ERROR: container '$VAULT_CONTAINER' is not running." >&2
  exit 1
fi

ROLE="${ROLE:-}"
if [[ -z "$ROLE" ]]; then
  printf 'Token role [bootstrap/seed]: '
  read -r ROLE
fi

case "$ROLE" in
  bootstrap)
    TTL="${TTL:-1h}"
    POLICY_NAME="k3s-bootstrap"
    POLICY_HCL=$(cat <<'EOF'
path "sys/auth/k3s" { capabilities = ["create", "read", "update", "sudo"] }
path "sys/mounts/k8s" { capabilities = ["create", "read", "update", "sudo"] }
path "auth/k3s/*" { capabilities = ["create", "read", "update", "delete", "list"] }
path "sys/policies/acl/k3s-eso" { capabilities = ["create", "read", "update"] }
path "k8s/data/*" { capabilities = ["create", "read", "update", "delete", "list"] }
path "k8s/metadata/*" { capabilities = ["read", "list", "delete"] }
EOF
)
    ;;
  seed)
    TTL="${TTL:-24h}"
    POLICY_NAME="k3s-seed"
    POLICY_HCL=$(cat <<'EOF'
path "sys/mounts/k8s" { capabilities = ["read"] }
path "k8s/data/apps/*" { capabilities = ["create", "read", "update"] }
path "k8s/metadata/apps/*" { capabilities = ["read", "list"] }
EOF
)
    ;;
  *)
    echo "ERROR: invalid ROLE '$ROLE' (expected 'bootstrap' or 'seed')." >&2
    exit 1
    ;;
esac

if [[ -z "${VAULT_TOKEN:-}" ]]; then
  printf 'Root/admin VAULT_TOKEN (hidden): '
  read -rs VAULT_TOKEN
  printf '\n'
fi

vx() {
  docker exec -i \
    -e "VAULT_ADDR=$VAULT_ADDR" \
    -e "VAULT_CACERT=$VAULT_CACERT" \
    -e "VAULT_TOKEN=$VAULT_TOKEN" \
    "$VAULT_CONTAINER" vault "$@"
}

if ! vx token lookup >/dev/null 2>&1; then
  echo "ERROR: root/admin token rejected." >&2
  exit 1
fi

printf '%s\n' "$POLICY_HCL" | vx policy write "$POLICY_NAME" - >/dev/null

MINTED=$(vx token create \
  -orphan \
  -policy="$POLICY_NAME" \
  -ttl="$TTL" \
  -display-name="k3s-$ROLE" \
  -format=json | tr -d ' \n' | sed -n 's/.*"client_token":"\([^"]*\)".*/\1/p')

[[ -n "$MINTED" ]] || { echo "ERROR: failed to mint token for role '$ROLE'." >&2; exit 1; }

printf '\nrole=%s policy=%s ttl=%s\n%s\n\n' "$ROLE" "$POLICY_NAME" "$TTL" "$MINTED"

if [[ "$REVOKE_ROOT" == "1" ]]; then
  vx token revoke -self >/dev/null
  echo "root/admin token revoked."
fi