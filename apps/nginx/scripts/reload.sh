#!/usr/bin/env bash
set -euo pipefail

CONTAINER_NAME="${NGINX_CONTAINER:-nginx}"
CONF_FILE="${NGINX_CONF_FILE:-./conf.d/default.conf}"
CONTAINER_CONF="${NGINX_CONTAINER_CONF:-/etc/nginx/conf.d/default.conf}"

require_running_container() {
  if ! docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null | grep -q '^true$'; then
    echo "container '$CONTAINER_NAME' is not running" >&2
    exit 1
  fi
}

copy_conf_to_container() {
  docker cp "$CONF_FILE" "${CONTAINER_NAME}:${CONTAINER_CONF}"
}

test_nginx_config() {
  docker exec "$CONTAINER_NAME" nginx -t
}

reload_nginx_service() {
  docker exec "$CONTAINER_NAME" nginx -s reload
}

main() {
  require_running_container
  copy_conf_to_container
  test_nginx_config
  reload_nginx_service
  echo "reloaded '$CONTAINER_NAME' with $CONF_FILE"
}

main "$@"