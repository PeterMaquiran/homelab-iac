#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CONTAINER_NAME="${NGINX_CONTAINER:-nginx}"
CONF_FILE="${NGINX_CONF_FILE:-$APP_DIR/nginx.conf}"
CERT_DIR="${NGINX_SSL_DIR:-$APP_DIR/certs}"
ENV_FILE="${NGINX_ENV_FILE:-$APP_DIR/.env}"
CONTAINER_CONF="${NGINX_CONTAINER_CONF:-/etc/nginx/nginx.conf}"
COMPOSE_ARGS=(-f "$APP_DIR/docker-compose.yml" --project-directory "$APP_DIR")

if [ -s "$ENV_FILE" ]; then
  COMPOSE_ARGS+=(--env-file "$ENV_FILE")
fi

require_source_file() {
  if [ ! -s "$CONF_FILE" ]; then
    echo "config file '$CONF_FILE' is missing or empty" >&2
    exit 1
  fi
}

ensure_certs() {
  if [ ! -s "$CERT_DIR/fullchain.pem" ] || [ ! -s "$CERT_DIR/privkey.pem" ] || [ ! -s "$CERT_DIR/ca.crt" ]; then
    NGINX_SSL_DIR="$CERT_DIR" "$SCRIPT_DIR/gen-lab-certs.sh"
  fi
}

ensure_seeded_container() {
  if ! docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null | grep -q '^true$'; then
    docker compose "${COMPOSE_ARGS[@]}" up -d --no-start
    docker cp "$CONF_FILE" "${CONTAINER_NAME}:${CONTAINER_CONF}"
    docker compose "${COMPOSE_ARGS[@]}" up -d
  fi
}

sync_and_reload() {
  docker cp "$CONF_FILE" "${CONTAINER_NAME}:${CONTAINER_CONF}"
  docker exec "$CONTAINER_NAME" nginx -t -c "$CONTAINER_CONF"
  docker exec "$CONTAINER_NAME" nginx -s reload -c "$CONTAINER_CONF"
}

main() {
  require_source_file
  ensure_certs
  ensure_seeded_container
  sync_and_reload
  echo "reloaded '$CONTAINER_NAME' with $CONF_FILE -> $CONTAINER_CONF"
}

main "$@"