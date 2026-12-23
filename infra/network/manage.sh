#!/usr/bin/env bash
set -euo pipefail

CMD="${1:-}"
YAML_FILE="${2:-infra/network/networks.yml}"
CHAIN_EGRESS="DOCKER_EGRESS_CTL"
CHAIN_INGRESS="DOCKER_INGRESS_CTL"
IPSET_PREFIX="docker_egress_"
IPSET_ING_PREFIX="docker_ingress_"

usage() {
  cat >&2 <<EOF
Usage: $0 {caps|up|down|status|firewall-sync|firewall-down|verify} [networks.yml]

Commands:
  caps           Show which OS tools/packages are already installed
  up             Create missing Docker networks from YAML and sync firewall rules
  down           Remove Docker networks in reverse order (when unused)
  status         Show network state, IPAM config, and egress/ingress policies
  firewall-sync  Atomically rebuild $CHAIN_EGRESS and $CHAIN_INGRESS from YAML
  firewall-down  Remove hooks, delete managed chains, and destroy managed ipsets
  verify         Print capabilities, iptables chains, and ipsets
EOF
  exit 1
}

[[ -n "$CMD" ]] || usage
[[ -f "$YAML_FILE" ]] || { echo "File not found: $YAML_FILE" >&2; exit 1; }

has_cmd() { command -v "$1" >/dev/null 2>&1; }
has_pyyaml() { has_cmd python3 && python3 -c "import yaml" >/dev/null 2>&1; }
has_ipset() { has_cmd ipset && sudo ipset list >/dev/null 2>&1; }
net_exists() { docker network inspect "$1" >/dev/null 2>&1; }

print_caps() {
  echo "docker:        $(has_cmd docker && echo installed || echo missing)"
  echo "iptables:      $(has_cmd iptables && echo installed || echo missing)"
  echo "ipset:         $(has_ipset && echo installed/ready || echo missing)"
  echo "nft:           $(has_cmd nft && echo installed || echo missing)"
  echo "python3:       $(has_cmd python3 && echo installed || echo missing)"
  echo "python3-yaml:  $(has_pyyaml && echo installed || echo missing)"
  echo "netfilter-per: $(dpkg -s netfilter-persistent >/dev/null 2>&1 && echo installed || echo missing)"
}

# Records separated by 0x1f, fields by 0x1e:
# 0:name | 1:driver | 2:subnet | 3:ip_range | 4:gateway | 5:internal |
# 6:egress | 7:allow_dns | 8:ports_csv | 9:cidrs_csv |
# 10:ingress | 11:ing_ports_csv | 12:ing_cidrs_csv
read_networks_records() {
  if has_pyyaml; then
    python3 - "$YAML_FILE" <<'PY'
import sys, yaml

with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = yaml.safe_load(f) or {}

seen = set()
for n in (data.get("networks") or []):
    if not isinstance(n, dict):
        continue
    name = str(n.get("name", "")).strip()
    if not name or name in seen:
        continue
    seen.add(name)

    driver = str(n.get("driver", "bridge")).strip()
    subnet = str(n.get("subnet", "")).strip()
    ip_range = str(n.get("ip_range", "")).strip()
    gateway = str(n.get("gateway", "")).strip()
    internal = "true" if n.get("internal") is True else "false"
    egress = str(n.get("egress", "allow")).strip().lower()
    allow_dns = "true" if n.get("allow_dns") is True else "false"

    ports = ",".join(str(p).strip() for p in (n.get("allow_tcp_ports") or []) if str(p).strip())
    cidrs = ",".join(str(c).strip() for c in (n.get("allow_cidrs") or []) if str(c).strip())

    ingress = str(n.get("ingress", "allow")).strip().lower()
    ing_ports = ",".join(str(p).strip() for p in (n.get("ingress_tcp_ports") or []) if str(p).strip())
    ing_cidrs = ",".join(str(c).strip() for c in (n.get("ingress_allow_cidrs") or []) if str(c).strip())

    fields = [
        name, driver, subnet, ip_range, gateway, internal,
        egress, allow_dns, ports, cidrs,
        ingress, ing_ports, ing_cidrs,
    ]
    sys.stdout.write("\x1e".join(fields) + "\x1f")
PY
  else
    awk '
      function trim(s) {
        sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s)
        gsub(/^["'\'']|["'\'']$/, "", s); return s
      }
      function append_csv(cur, val) {
        if (val == "") return cur
        return (cur == "" ? val : cur "," val)
      }
      function flush() {
        if (name != "" && !(name in seen)) {
          seen[name] = 1
          printf "%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1e%s\x1f",
            name, (driver==""?"bridge":driver), subnet, ip_range, gateway,
            (internal==""?"false":internal), (egress==""?"allow":egress),
            (allow_dns==""?"false":allow_dns), ports, cidrs,
            (ingress==""?"allow":ingress), ing_ports, ing_cidrs
        }
        name=driver=subnet=ip_range=gateway=internal=""
        egress=allow_dns=ports=cidrs=ingress=ing_ports=ing_cidrs=mode=""
      }
      /^networks:[[:space:]]*$/ { in_nets=1; next }
      in_nets && /^[^[:space:]#-]/ { flush(); in_nets=0; next }
      !in_nets { next }
      /^[[:space:]]*-[[:space:]]*name:[[:space:]]*/ {
        flush(); v=$0; sub(/^.*name:[[:space:]]*/, "", v); name=trim(v); mode=""; next
      }
      /^[[:space:]]*allow_tcp_ports:[[:space:]]*$/         { mode="ports"; next }
      /^[[:space:]]*allow_cidrs:[[:space:]]*$/             { mode="cidrs"; next }
      /^[[:space:]]*ingress_tcp_ports:[[:space:]]*$/       { mode="ing_ports"; next }
      /^[[:space:]]*ingress_allow_cidrs:[[:space:]]*$/     { mode="ing_cidrs"; next }
      mode != "" && /^[[:space:]]*-[[:space:]]*/ {
        v=$0; sub(/^[[:space:]]*-[[:space:]]*/, "", v); sub(/[[:space:]]+#.*$/, "", v); v=trim(v)
        if (mode=="ports")          ports     = append_csv(ports, v)
        else if (mode=="cidrs")     cidrs     = append_csv(cidrs, v)
        else if (mode=="ing_ports") ing_ports = append_csv(ing_ports, v)
        else if (mode=="ing_cidrs") ing_cidrs = append_csv(ing_cidrs, v)
        next
      }
      {
        mode=""; line=$0; sub(/[[:space:]]+#.*$/, "", line)
        if (line ~ /^[[:space:]]*driver:[[:space:]]*/)              { sub(/^[^:]+:[[:space:]]*/, "", line); driver=trim(line) }
        else if (line ~ /^[[:space:]]*subnet:[[:space:]]*/)         { sub(/^[^:]+:[[:space:]]*/, "", line); subnet=trim(line) }
        else if (line ~ /^[[:space:]]*ip_range:[[:space:]]*/)       { sub(/^[^:]+:[[:space:]]*/, "", line); ip_range=trim(line) }
        else if (line ~ /^[[:space:]]*gateway:[[:space:]]*/)        { sub(/^[^:]+:[[:space:]]*/, "", line); gateway=trim(line) }
        else if (line ~ /^[[:space:]]*internal:[[:space:]]*/)       { sub(/^[^:]+:[[:space:]]*/, "", line); internal=tolower(trim(line)) }
        else if (line ~ /^[[:space:]]*egress:[[:space:]]*/)         { sub(/^[^:]+:[[:space:]]*/, "", line); egress=tolower(trim(line)) }
        else if (line ~ /^[[:space:]]*allow_dns:[[:space:]]*/)      { sub(/^[^:]+:[[:space:]]*/, "", line); allow_dns=tolower(trim(line)) }
        else if (line ~ /^[[:space:]]*ingress:[[:space:]]*/)        { sub(/^[^:]+:[[:space:]]*/, "", line); ingress=tolower(trim(line)) }
      }
      END { flush() }
    ' "$YAML_FILE"
  fi
}

ensure_chain_hooks() {
  has_cmd iptables || { echo "iptables not installed; skipping firewall rules." >&2; return 1; }
  local ch
  for ch in "$CHAIN_EGRESS" "$CHAIN_INGRESS"; do
    sudo iptables -N "$ch" 2>/dev/null || true
    if ! sudo iptables -C DOCKER-USER -j "$ch" >/dev/null 2>&1; then
      sudo iptables -I DOCKER-USER 1 -j "$ch"
    fi
  done
}

sync_ipset_atomic() {
  local set_name="$1"
  shift
  local -a cidrs=("$@")
  sudo ipset create "${set_name}_tmp" hash:net -exist
  sudo ipset flush "${set_name}_tmp"
  local cidr
  for cidr in "${cidrs[@]}"; do
    sudo ipset add "${set_name}_tmp" "$cidr" -exist
  done
  sudo ipset create "$set_name" hash:net -exist
  sudo ipset swap "${set_name}_tmp" "$set_name"
  sudo ipset destroy "${set_name}_tmp"
}

cleanup_managed_ipsets() {
  has_ipset || return 0
  local name
  while IFS= read -r name; do
    if [[ "$name" == "${IPSET_PREFIX}"* || "$name" == "${IPSET_ING_PREFIX}"* ]]; then
      sudo ipset destroy "$name" 2>/dev/null || true
    fi
  done < <(sudo ipset list -name 2>/dev/null || true)
}

sync_egress_chain() {
  local use_ipset="$1"
  sudo iptables -F "$CHAIN_EGRESS"
  sudo iptables -A "$CHAIN_EGRESS" -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

  local record
  while IFS= read -r -d $'\x1f' record; do
    [[ -n "${record//[$'\n\r ']/}" ]] || continue
    IFS=$'\x1e' read -r name driver subnet ip_range gateway internal egress allow_dns ports_csv cidrs_csv ingress ing_ports_csv ing_cidrs_csv <<< "$record"
    [[ -n "$subnet" ]] || continue

    case "$egress" in
      block)
        sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -d "$subnet" -j ACCEPT
        sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -j DROP
        echo "[egress:block]     $name ($subnet)"
        ;;
      allowlist)
        sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -d "$subnet" -j ACCEPT
        if [[ "$allow_dns" == "true" && -n "$gateway" ]]; then
          sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -d "$gateway" -p udp --dport 53 -j ACCEPT
          sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -d "$gateway" -p tcp --dport 53 -j ACCEPT
        fi

        local -a ports=() cidrs=()
        [[ -n "$ports_csv" ]] && IFS=',' read -r -a ports <<< "$ports_csv"
        [[ -n "$cidrs_csv" ]] && IFS=',' read -r -a cidrs <<< "$cidrs_csv"

        if [[ ${#cidrs[@]} -gt 0 ]]; then
          if [[ "$use_ipset" -eq 1 ]]; then
            local set_name="${IPSET_PREFIX}${name}"
            sync_ipset_atomic "$set_name" "${cidrs[@]}"
            if [[ ${#ports[@]} -gt 0 ]]; then
              local port
              for port in "${ports[@]}"; do
                sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -m set --match-set "$set_name" dst -p tcp --dport "$port" -j ACCEPT
              done
            else
              sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -m set --match-set "$set_name" dst -j ACCEPT
            fi
          else
            local cidr port
            for cidr in "${cidrs[@]}"; do
              if [[ ${#ports[@]} -gt 0 ]]; then
                for port in "${ports[@]}"; do
                  sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -d "$cidr" -p tcp --dport "$port" -j ACCEPT
                done
              else
                sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -d "$cidr" -j ACCEPT
              fi
            done
          fi
        fi

        sudo iptables -A "$CHAIN_EGRESS" -s "$subnet" -j DROP
        echo "[egress:allowlist] $name ($subnet, backend=$([[ $use_ipset -eq 1 ]] && echo ipset || echo iptables))"
        ;;
      allow)
        echo "[egress:allow]     $name ($subnet)"
        ;;
      *)
        echo "[warn] unknown egress '$egress' for $name; leaving open" >&2
        ;;
    esac
  done < <(read_networks_records)
}

sync_ingress_chain() {
  local use_ipset="$1"
  sudo iptables -F "$CHAIN_INGRESS"
  sudo iptables -A "$CHAIN_INGRESS" -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

  local record
  while IFS= read -r -d $'\x1f' record; do
    [[ -n "${record//[$'\n\r ']/}" ]] || continue
    IFS=$'\x1e' read -r name driver subnet ip_range gateway internal egress allow_dns ports_csv cidrs_csv ingress ing_ports_csv ing_cidrs_csv <<< "$record"
    [[ -n "$subnet" ]] || continue

    case "$ingress" in
      block)
        sudo iptables -A "$CHAIN_INGRESS" -s "$subnet" -d "$subnet" -j ACCEPT
        sudo iptables -A "$CHAIN_INGRESS" -d "$subnet" -j DROP
        echo "[ingress:block]     $name ($subnet)"
        ;;
      allowlist)
        sudo iptables -A "$CHAIN_INGRESS" -s "$subnet" -d "$subnet" -j ACCEPT

        local -a ing_ports=() ing_cidrs=()
        [[ -n "$ing_ports_csv" ]] && IFS=',' read -r -a ing_ports <<< "$ing_ports_csv"
        [[ -n "$ing_cidrs_csv" ]] && IFS=',' read -r -a ing_cidrs <<< "$ing_cidrs_csv"

        if [[ ${#ing_cidrs[@]} -gt 0 ]]; then
          if [[ "$use_ipset" -eq 1 ]]; then
            local set_name="${IPSET_ING_PREFIX}${name}"
            sync_ipset_atomic "$set_name" "${ing_cidrs[@]}"
            if [[ ${#ing_ports[@]} -gt 0 ]]; then
              local port
              for port in "${ing_ports[@]}"; do
                sudo iptables -A "$CHAIN_INGRESS" -m set --match-set "$set_name" src -d "$subnet" -p tcp --dport "$port" -j ACCEPT
              done
            else
              sudo iptables -A "$CHAIN_INGRESS" -m set --match-set "$set_name" src -d "$subnet" -j ACCEPT
            fi
          else
            local src port
            for src in "${ing_cidrs[@]}"; do
              if [[ ${#ing_ports[@]} -gt 0 ]]; then
                for port in "${ing_ports[@]}"; do
                  sudo iptables -A "$CHAIN_INGRESS" -s "$src" -d "$subnet" -p tcp --dport "$port" -j ACCEPT
                done
              else
                sudo iptables -A "$CHAIN_INGRESS" -s "$src" -d "$subnet" -j ACCEPT
              fi
            done
          fi
        fi

        sudo iptables -A "$CHAIN_INGRESS" -d "$subnet" -j DROP
        echo "[ingress:allowlist] $name ($subnet, backend=$([[ $use_ipset -eq 1 ]] && echo ipset || echo iptables))"
        ;;
      allow)
        echo "[ingress:allow]     $name ($subnet)"
        ;;
      *)
        echo "[warn] unknown ingress '$ingress' for $name; leaving open" >&2
        ;;
    esac
  done < <(read_networks_records)
}

sync_firewall() {
  ensure_chain_hooks || return 0
  local use_ipset=0
  has_ipset && use_ipset=1
  sync_egress_chain "$use_ipset"
  sync_ingress_chain "$use_ipset"
}

teardown_firewall() {
  if has_cmd iptables; then
    local ch
    for ch in "$CHAIN_EGRESS" "$CHAIN_INGRESS"; do
      sudo iptables -D DOCKER-USER -j "$ch" 2>/dev/null || true
      sudo iptables -F "$ch" 2>/dev/null || true
      sudo iptables -X "$ch" 2>/dev/null || true
    done
  fi
  cleanup_managed_ipsets
  echo "[firewall] torn down $CHAIN_EGRESS and $CHAIN_INGRESS"
}

cmd_up() {
  has_cmd docker || { echo "docker is not installed." >&2; exit 1; }
  local record
  while IFS= read -r -d $'\x1f' record; do
    [[ -n "${record//[$'\n\r ']/}" ]] || continue
    IFS=$'\x1e' read -r name driver subnet ip_range gateway internal egress allow_dns ports_csv cidrs_csv ingress ing_ports_csv ing_cidrs_csv <<< "$record"
    if net_exists "$name"; then
      echo "[exists]  $name"
      continue
    fi
    local -a args=(create --driver "$driver")
    [[ -n "$subnet" ]] && args+=(--subnet "$subnet")
    [[ -n "$ip_range" ]] && args+=(--ip-range "$ip_range")
    [[ -n "$gateway" ]] && args+=(--gateway "$gateway")
    [[ "$internal" == "true" ]] && args+=(--internal)
    args+=(--label "managed_by=manage.sh" --label "egress_policy=$egress" --label "ingress_policy=$ingress" "$name")
    docker network "${args[@]}"
    echo "[created] $name (egress=$egress, ingress=$ingress)"
  done < <(read_networks_records)
  sync_firewall
}

cmd_down() {
  has_cmd docker || { echo "docker is not installed." >&2; exit 1; }
  local -a records=()
  local record
  while IFS= read -r -d $'\x1f' record; do
    [[ -n "${record//[$'\n\r ']/}" ]] || continue
    records+=("$record")
  done < <(read_networks_records)

  local i
  for (( i=${#records[@]}-1; i>=0; i-- )); do
    IFS=$'\x1e' read -r name _ <<< "${records[$i]}"
    net_exists "$name" || { echo "[missing] $name"; continue; }
    docker network rm "$name" >/dev/null 2>&1 && echo "[removed] $name" || echo "[busy/err] $name" >&2
  done
}

cmd_status() {
  has_cmd docker || { echo "docker is not installed." >&2; exit 1; }
  local record
  while IFS= read -r -d $'\x1f' record; do
    [[ -n "${record//[$'\n\r ']/}" ]] || continue
    IFS=$'\x1e' read -r name _ _ _ _ _ egress _ _ _ ingress _ _ <<< "$record"
    if ! net_exists "$name"; then
      echo "[down]    $name (egress=$egress, ingress=$ingress)"
      continue
    fi
    info=$(docker network inspect "$name" --format '{{.Driver}} | {{range .IPAM.Config}}{{.Subnet}} gw={{.Gateway}} range={{.IPRange}}{{end}}')
    echo "[up]      $name (egress=$egress, ingress=$ingress, $info)"
  done < <(read_networks_records)
}

cmd_verify() {
  print_caps
  if has_cmd iptables; then
    echo "--- DOCKER-USER ---"
    sudo iptables -S DOCKER-USER || true
    echo "--- $CHAIN_EGRESS ---"
    sudo iptables -S "$CHAIN_EGRESS" || true
    echo "--- $CHAIN_INGRESS ---"
    sudo iptables -S "$CHAIN_INGRESS" || true
  fi
  if has_ipset; then
    echo "--- ipset ---"
    sudo ipset list -name || true
  fi
}

case "$CMD" in
  caps)          print_caps ;;
  up)            cmd_up ;;
  down)          cmd_down ;;
  status)        cmd_status ;;
  firewall-sync) sync_firewall ;;
  firewall-down) teardown_firewall ;;
  verify)        cmd_verify ;;
  *)             usage ;;
esac