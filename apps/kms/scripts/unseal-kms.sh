#!/usr/bin/env bash
# Unseal vault-kms using Shamir unseal keys (hidden input, never stored).
set -euo pipefail

CONTAINER="${KMS_CONTAINER:-vault-kms}"
THRESHOLD="${KEY_THRESHOLD:-2}"

KMS_EXEC=(
  docker exec
  -e VAULT_ADDR="https://127.0.0.1:8200"
  -e VAULT_CACERT="/certs/ca.crt"
  -e VAULT_CLIENT_CERT="/certs/kms-admin.crt"
  -e VAULT_CLIENT_KEY="/certs/kms-admin.key"
)

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "ERROR: $CONTAINER container is not running. Run: make up" >&2
  exit 1
fi

status_json="$("${KMS_EXEC[@]}" "$CONTAINER" vault status -format=json 2>/dev/null || true)"
if [[ -z "$status_json" ]]; then
  echo "ERROR: Unable to query vault status inside $CONTAINER." >&2
  exit 1
fi

if ! grep -Eq '"initialized": *true' <<<"$status_json"; then
  echo "ERROR: $CONTAINER is not initialized. Run: make init" >&2
  exit 1
fi

if grep -Eq '"sealed": *false' <<<"$status_json"; then
  echo "$CONTAINER is already unsealed."
  exit 0
fi

# Read threshold from Vault if available, otherwise fall back to KEY_THRESHOLD.
if command -v jq >/dev/null 2>&1; then
  parsed_t="$(jq -r '.t // empty' <<<"$status_json")"
  [[ -n "$parsed_t" ]] && THRESHOLD="$parsed_t"
fi

echo "Unsealing $CONTAINER (requires $THRESHOLD key share(s))..."

for ((i = 1; i <= THRESHOLD; i++)); do
  read -rsp "Unseal key $i of $THRESHOLD: " key
  echo

  # Strip any \r, spaces, or newlines introduced by terminal paste.
  key="$(printf '%s' "$key" | tr -d '[:space:]')"
  if [[ -z "$key" ]]; then
    echo "ERROR: Empty key provided." >&2
    exit 1
  fi

  out="$("${KMS_EXEC[@]}" "$CONTAINER" vault operator unseal -format=json "$key")"
  unset key

  if grep -Eq '"sealed": *false' <<<"$out"; then
    echo "$CONTAINER is now unsealed."
    exit 0
  fi
done

echo "WARNING: Submitted $THRESHOLD keys, but Vault still reports sealed. Check status:" >&2
"${KMS_EXEC[@]}" "$CONTAINER" vault status || true
exit 1