#!/usr/bin/env bash
# Mint a fresh 24h seeder token from a root/admin token.
# Token comes from VAULT_TOKEN, or is prompted for (hidden input).
# REVOKE_ROOT=1 revokes the supplied token afterwards (use only for a temporary root token).
set -euo pipefail

if ! docker ps --format '{{.Names}}' | grep -qx vault; then
  echo "ERROR: vault container is not running (make -C app/vault up)" >&2
  exit 1
fi

if [[ -z "${VAULT_TOKEN:-}" ]]; then
  read -rsp "Root/admin token: " VAULT_TOKEN; echo
fi

vx(){ docker exec -i -e VAULT_TOKEN="$VAULT_TOKEN" vault vault "$@"; }

if ! vx token lookup >/dev/null 2>&1; then
  echo "ERROR: token rejected" >&2
  exit 1
fi

SEED=$(vx token create -orphan -policy=seeder -ttl=24h -format=json \
  | tr -d ' \n' | sed -n 's/.*"client_token":"\([^"]*\)".*/\1/p')
[[ -n "$SEED" ]] || { echo "ERROR: seeder token creation failed (does the 'seeder' policy exist?)" >&2; exit 1; }

echo
echo "Seeder token (24h, for 'make seed'): $SEED"
echo

if [[ "${REVOKE_ROOT:-0}" == 1 ]]; then
  vx token revoke -self >/dev/null && echo "supplied token revoked"
fi