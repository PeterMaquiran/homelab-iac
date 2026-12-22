#!/usr/bin/env bash
set -euo pipefail

printf 'Paste KMS transit seal token (hidden): '
read -rs TOKEN
printf '\n'

TOKEN=$(printf '%s' "$TOKEN" | tr -d '[:space:]')
if [[ -z "$TOKEN" ]]; then
  echo "ERROR: empty token." >&2
  exit 1
fi

printf '%s\n' "$TOKEN" | docker run --rm -i \
  -v vault_seal_token:/run/vault-seal \
  "${VAULT_IMAGE:-hashicorp/vault:1.18}" sh -c '
    set -eu
    mkdir -p /run/vault-seal
    chmod 0700 /run/vault-seal
    cat > /run/vault-seal/token
    chmod 0600 /run/vault-seal/token
  '

echo "Token persisted in Docker volume vault_vault_vault_seal_token."
docker compose up -d --force-recreate vault