#!/usr/bin/env bash
set -euo pipefail
: "${KC_REALM_URL:?e.g. https://keycloak.example.com/realms/homelab}"
: "${KC_CLIENT_SECRET:?client secret from Keycloak}"
g() { docker exec -u git "${GITEA_CONTAINER:-gitea}" gitea admin auth "$@"; }

MAP='{"gitea-org-owners":{"homelab":["Owners"]},"gitea-infra":{"homelab":["infra"]},"gitea-developers":{"homelab":["developers"]}}'
args=(--name keycloak --provider openidConnect
  --key "${KC_CLIENT_ID:-gitea}" --secret "$KC_CLIENT_SECRET"
  --auto-discover-url "$KC_REALM_URL/.well-known/openid-configuration"
  --group-claim-name groups --group-team-map "$MAP" --group-team-map-removal)

id="$(g list | awk '$2 == "keycloak" {print $1}')"
if [[ -n "$id" ]]; then g update-oauth --id "$id" "${args[@]}"; else g add-oauth "${args[@]}"; fi
