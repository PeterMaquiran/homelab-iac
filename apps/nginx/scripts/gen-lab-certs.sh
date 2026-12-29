#!/usr/bin/env bash
set -euo pipefail

SSL_DIR="${NGINX_SSL_DIR:-./certs}"
BASE_DOMAIN="${NGINX_BASE_DOMAIN:-test.lan}"
SUBDOMAINS_RAW="${NGINX_SUBDOMAINS:-gitea komodo auth grafana kuma ntfy zipkin alloy}"
DAYS="${NGINX_CERT_DAYS:-825}"
FORCE="${FORCE:-0}"

SUBDOMAINS=()
FQDNS=()
SAN_LINE=""
TMP_DIR=""

require_openssl() {
  if ! command -v openssl >/dev/null 2>&1; then
    echo "openssl is required on the host to generate lab certs" >&2
    exit 1
  fi
}

cleanup_tmp() {
  if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}

build_domains_and_san() {
  read -r -a SUBDOMAINS <<< "$SUBDOMAINS_RAW"
  if [ "${#SUBDOMAINS[@]}" -eq 0 ]; then
    echo "NGINX_SUBDOMAINS must contain at least one subdomain" >&2
    exit 1
  fi

  local san_entries=()
  local sub fqdn
  for sub in "${SUBDOMAINS[@]}"; do
    fqdn="${sub}.${BASE_DOMAIN}"
    FQDNS+=("$fqdn")
    san_entries+=("DNS:${fqdn}")
  done

  SAN_LINE="subjectAltName=$(IFS=,; echo "${san_entries[*]}")"
}

certs_already_exist() {
  [[ "$FORCE" != "1" && -s "$SSL_DIR/fullchain.pem" && -s "$SSL_DIR/privkey.pem" && -s "$SSL_DIR/ca.crt" ]]
}

generate_lab_ca() {
  openssl genrsa -out "$TMP_DIR/ca.key" 2048 2>/dev/null
  openssl req -x509 -new -key "$TMP_DIR/ca.key" -sha256 -days "$DAYS" \
    -subj "/CN=nginx-lab-ca" -out "$TMP_DIR/ca.crt" 2>/dev/null
}

sign_server_cert() {
  local primary_cn="${FQDNS[0]}"

  openssl genrsa -out "$TMP_DIR/privkey.pem" 2048 2>/dev/null
  openssl req -new -key "$TMP_DIR/privkey.pem" -subj "/CN=${primary_cn}" -out "$TMP_DIR/server.csr" 2>/dev/null

  cat > "$TMP_DIR/server.ext" <<EOF
${SAN_LINE}
extendedKeyUsage=serverAuth
EOF

  openssl x509 -req -in "$TMP_DIR/server.csr" \
    -CA "$TMP_DIR/ca.crt" -CAkey "$TMP_DIR/ca.key" -CAcreateserial \
    -sha256 -days "$DAYS" -extfile "$TMP_DIR/server.ext" -out "$TMP_DIR/server.crt" 2>/dev/null

  cat "$TMP_DIR/server.crt" "$TMP_DIR/ca.crt" > "$TMP_DIR/fullchain.pem"
}

install_cert_bundle() {
  mkdir -p "$SSL_DIR"
  install -m 0644 "$TMP_DIR/ca.crt" "$SSL_DIR/ca.crt"
  install -m 0644 "$TMP_DIR/server.crt" "$SSL_DIR/server.crt"
  install -m 0644 "$TMP_DIR/fullchain.pem" "$SSL_DIR/fullchain.pem"
  install -m 0600 "$TMP_DIR/ca.key" "$SSL_DIR/ca.key"
  install -m 0600 "$TMP_DIR/privkey.pem" "$SSL_DIR/privkey.pem"
}

main() {
  build_domains_and_san

  if certs_already_exist; then
    echo "certs already exist in $SSL_DIR (set FORCE=1 to regenerate)"
    exit 0
  fi

  require_openssl
  umask 077
  TMP_DIR="$(mktemp -d)"
  trap cleanup_tmp EXIT

  generate_lab_ca
  sign_server_cert
  install_cert_bundle

  echo "generated lab CA and SAN certs in $SSL_DIR (${FQDNS[*]})"
}

main "$@"