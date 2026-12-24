#!/bin/sh
# Source Vault Agent render from tmpfs (render_komodo -> /run/vault-env/.env). No host disk.
set -eu

ENV_FILE=/run/vault-env/.env
role="${VAULT_ENV_ROLE:?}"

wait_for_env() {
  i=0
  while [ ! -s "$ENV_FILE" ]; do
    i=$((i + 1))
    [ "$i" -le 90 ] || { echo "komodo: timed out waiting for $ENV_FILE" >&2; exit 1; }
    sleep 1
  done
}

wait_for_env
# shellcheck disable=SC1090
set -a
. "$ENV_FILE"
set +a

strip_core_secrets() {
  unset KOMODO_DATABASE_PASSWORD KOMODO_DATABASE_USERNAME
  unset KOMODO_JWT_SECRET KOMODO_WEBHOOK_SECRET
  unset KOMODO_INIT_ADMIN_PASSWORD KOMODO_INIT_ADMIN_USERNAME
  unset KOMODO_OIDC_CLIENT_SECRET KOMODO_GITHUB_OAUTH_SECRET KOMODO_GOOGLE_OAUTH_SECRET
  unset KOMODO_AWS_ACCESS_KEY_ID KOMODO_AWS_SECRET_ACCESS_KEY
}

case "$role" in
  mongo)
    if [ -n "${KOMODO_DATABASE_USERNAME:-}" ] && [ -n "${KOMODO_DATABASE_PASSWORD:-}" ]; then
      export MONGO_INITDB_ROOT_USERNAME="$KOMODO_DATABASE_USERNAME"
      export MONGO_INITDB_ROOT_PASSWORD="$KOMODO_DATABASE_PASSWORD"
    fi
    ;;
  core)
    export KOMODO_DATABASE_ADDRESS="${KOMODO_DATABASE_ADDRESS:-mongo:27017}"
    ;;
  periphery)
    strip_core_secrets
    export PERIPHERY_CORE_ADDRESS="${PERIPHERY_CORE_ADDRESS:-ws://komodo-core:9120}"
    ;;
  *)
    echo "komodo: unknown VAULT_ENV_ROLE=$role" >&2
    exit 1
    ;;
esac

exec "$@"