#!/usr/bin/env bash
set -euo pipefail

VAULT_CONTAINER="${VAULT_CONTAINER:-vault}"
VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
VAULT_CACERT="${VAULT_CACERT:-/vault/certs/ca.crt}"
SHARES_REQUIRED="${SHARES_REQUIRED:-3}"

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required." >&2; exit 1; }
docker ps --format '{{.Names}}' | grep -qx "$VAULT_CONTAINER" || {
  echo "ERROR: container '$VAULT_CONTAINER' is not running." >&2
  exit 1
}

vx() {
  docker exec -i \
    -e "VAULT_ADDR=$VAULT_ADDR" \
    -e "VAULT_CACERT=$VAULT_CACERT" \
    "$VAULT_CONTAINER" vault "$@"
}

INIT_JSON=$(vx operator generate-root -init -format=json)
NONCE=$(printf '%s' "$INIT_JSON" | jq -r '.nonce')
OTP=$(printf '%s' "$INIT_JSON" | jq -r '.otp')

[[ -n "$NONCE" && "$NONCE" != "null" && -n "$OTP" && "$OTP" != "null" ]] || {
  echo "ERROR: failed to initialize generate-root ceremony." >&2
  exit 1
}

ENCODED=""
for i in $(seq 1 "$SHARES_REQUIRED"); do
  printf 'Recovery key %d/%d (hidden): ' "$i" "$SHARES_REQUIRED" >&2
  read -rs SHARE
  printf '\n' >&2
  [[ -n "$SHARE" ]] || { echo "ERROR: empty recovery key." >&2; exit 1; }

  if [[ "$i" -lt "$SHARES_REQUIRED" ]]; then
    vx operator generate-root -nonce="$NONCE" "$SHARE" >/dev/null
  else
    ENCODED=$(vx operator generate-root -format=json -nonce="$NONCE" "$SHARE" | jq -r '.encoded_token')
  fi
done

[[ -n "$ENCODED" && "$ENCODED" != "null" ]] || {
  echo "ERROR: did not receive encoded_token." >&2
  exit 1
}

TEMP_ROOT=$(vx operator generate-root -decode="$ENCODED" -otp="$OTP" | tr -d '[:space:]')
[[ -n "$TEMP_ROOT" ]] || { echo "ERROR: failed to decode root token." >&2; exit 1; }

printf '%s\n' "$TEMP_ROOT"