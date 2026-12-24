#!/usr/bin/env bash
# One-time KMS init. Keys + root token are shown ONCE and never stored.
set -euo pipefail

SHARES=${KEY_SHARES:-3}
THRESH=${KEY_THRESHOLD:-2}

KMS_EXEC=(
  docker exec
  -e VAULT_ADDR="https://127.0.0.1:8200"
  -e VAULT_CACERT="/certs/ca.crt"
  -e VAULT_CLIENT_CERT="/certs/kms-admin.crt"
  -e VAULT_CLIENT_KEY="/certs/kms-admin.key"
)

if ! docker ps --format '{{.Names}}' | grep -qx vault-kms; then
  echo "ERROR: vault-kms container is not running. Run: make up" >&2
  exit 1
fi

for _ in $(seq 1 60); do
  rc=0
  "${KMS_EXEC[@]}" vault-kms vault status >/dev/null 2>&1 || rc=$?
  [[ $rc -eq 0 || $rc -eq 2 ]] && break
  sleep 2
done

read -rp "Enable KMS auto-unseal (transit)? [Y/n] " ans
AUTO_UNSEAL=1
[[ ${ans:-Y} =~ ^[Nn] ]] && AUTO_UNSEAL=0

st=$("${KMS_EXEC[@]}" vault-kms vault status -format=json 2>/dev/null || true)
if grep -Eq '"initialized": *true' <<<"$st"; then
  echo "KMS is already initialized."
  exit 1
fi

OUT=$("${KMS_EXEC[@]}" vault-kms vault operator init -key-shares="$SHARES" -key-threshold="$THRESH")
ROOT=$(sed -n 's/^Initial Root Token: //p' <<<"$OUT")

UNSEAL_KEYS=()
while IFS= read -r line; do
  key=$(printf '%s\n' "$line" | sed -n 's/^Unseal Key [0-9]*: //p')
  [ -n "$key" ] && UNSEAL_KEYS+=("$key")
done <<<"$OUT"

echo "=============================================================="
echo " SAVE THESE NOW (password manager / split between people)."
echo " They are shown ONCE and are not stored anywhere."
echo "=============================================================="
printf '\n'
printf '%s\n' "$OUT" | grep -E '^(Unseal Key [0-9]+:|Initial Root Token:)'
printf '\n'
echo "SAVE ONCE (shown once, not stored). Press ENTER to clear..."
read -r _
printf '\033c'

if [[ "$AUTO_UNSEAL" -eq 0 ]]; then
  echo "Auto-unseal disabled. Unseal manually when needed."
  exit 0
fi

if [ "${#UNSEAL_KEYS[@]}" -lt "$THRESH" ]; then
  echo "ERROR: Expected $THRESH unseal keys, parsed ${#UNSEAL_KEYS[@]}; unseal manually." >&2
  exit 1
fi

for i in $(seq 0 $((THRESH - 1))); do
  "${KMS_EXEC[@]}" vault-kms vault operator unseal "${UNSEAL_KEYS[$i]}" >/dev/null
done

vx() {
  "${KMS_EXEC[@]}" -i -e VAULT_TOKEN="$ROOT" vault-kms vault "$@"
}

vx secrets list 2>/dev/null | grep -q '^transit/' || vx secrets enable transit
vx read transit/keys/autounseal >/dev/null 2>&1 || vx write -f transit/keys/autounseal type=aes256-gcm96
vx policy write autounseal - <<'EOF'
path "transit/encrypt/autounseal" { capabilities = ["update"] }
path "transit/decrypt/autounseal" { capabilities = ["update"] }
EOF

TOKEN=$(vx token create -orphan -policy=autounseal -period=720h -renewable=true -format=json \
  | tr -d ' \n' | sed -n 's/.*"client_token":"\([^"]*\)".*/\1/p')

docker exec -i vault-kms sh -c 'umask 077 && mkdir -p /kms-token && cat > /kms-token/token && chmod 0600 /kms-token/token' <<<"$TOKEN"
echo "Transit seal token (also written to /kms-token/token): $TOKEN"

read -rp "Revoke the KMS root token now? (recommended) [Y/n] " a
if [[ ${a:-Y} =~ ^[Yy] ]]; then
  vx token revoke -self >/dev/null && echo "KMS root token revoked"
fi