#!/usr/bin/env sh
set -eu

ACTION="${1:-status}"
CFG="${2:-/opt/infra/network/networks.yml}"

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required command: $1" >&2; exit 1; }
}

ensure_chains() {
  iptables -N DOCKER_EGRESS_CTL 2>/dev/null || true
  iptables -N DOCKER_INGRESS_CTL 2>/dev/null || true
  iptables -C DOCKER-USER -j DOCKER_EGRESS_CTL 2>/dev/null || iptables -I DOCKER-USER 1 -j DOCKER_EGRESS_CTL
  iptables -C DOCKER-USER -j DOCKER_INGRESS_CTL 2>/dev/null || iptables -I DOCKER-USER 2 -j DOCKER_INGRESS_CTL
}

create_networks() {
  [ -f "$CFG" ] || { echo "Config not found: $CFG" >&2; exit 1; }
  python3 - "$CFG" <<'PY'
import subprocess, sys, yaml

data = yaml.safe_load(open(sys.argv[1])) or {}
existing = set(
    line.split()[1]
    for line in subprocess.check_output(["docker", "network", "ls", "--format", "{{.ID}} {{.Name}}"], text=True).splitlines()
    if line.strip()
)
for net in data.get("networks", []):
    name = net["name"]
    if name in existing:
        continue
    cmd = ["docker", "network", "create", "--driver", net.get("driver", "bridge")]
    if net.get("internal"):
        cmd.append("--internal")
    if net.get("subnet"):
        cmd += ["--subnet", net["subnet"]]
    if net.get("ip_range"):
        cmd += ["--ip-range", net["ip_range"]]
    if net.get("gateway"):
        cmd += ["--gateway", net["gateway"]]
    cmd.append(name)
    subprocess.check_call(cmd)
    print(f"[created] {name}")
PY
}

firewall_sync() {
  require_cmd iptables
  ensure_chains
  iptables -F DOCKER_EGRESS_CTL
  iptables -F DOCKER_INGRESS_CTL
  [ -f "$CFG" ] || return 0
  python3 - "$CFG" <<'PY'
import subprocess, sys, yaml

data = yaml.safe_load(open(sys.argv[1])) or {}
for net in data.get("networks", []):
    subnet = net.get("subnet")
    if not subnet:
        continue
    egress = net.get("egress", "allow")
    if net.get("allow_dns"):
        subprocess.check_call(["iptables", "-A", "DOCKER_EGRESS_CTL", "-s", subnet, "-p", "udp", "--dport", "53", "-j", "ACCEPT"])
        subprocess.check_call(["iptables", "-A", "DOCKER_EGRESS_CTL", "-s", subnet, "-p", "tcp", "--dport", "53", "-j", "ACCEPT"])
    for port in net.get("allow_tcp_ports", []) or []:
        subprocess.check_call(["iptables", "-A", "DOCKER_EGRESS_CTL", "-s", subnet, "-p", "tcp", "--dport", str(port), "-j", "ACCEPT"])
    for cidr in net.get("allow_cidrs", []) or []:
        subprocess.check_call(["iptables", "-A", "DOCKER_EGRESS_CTL", "-s", subnet, "-d", cidr, "-j", "ACCEPT"])
    if egress == "block":
        subprocess.check_call(["iptables", "-A", "DOCKER_EGRESS_CTL", "-s", subnet, "-j", "DROP"])
    elif egress == "allowlist":
        subprocess.check_call(["iptables", "-A", "DOCKER_EGRESS_CTL", "-s", subnet, "-m", "state", "--state", "ESTABLISHED,RELATED", "-j", "ACCEPT"])
        subprocess.check_call(["iptables", "-A", "DOCKER_EGRESS_CTL", "-s", subnet, "-j", "DROP"])

    ingress = net.get("ingress", "allow")
    if ingress == "allowlist":
        for cidr in net.get("ingress_allow_cidrs", []) or ["0.0.0.0/0"]:
            for port in net.get("ingress_tcp_ports", []) or []:
                subprocess.check_call(["iptables", "-A", "DOCKER_INGRESS_CTL", "-d", subnet, "-s", cidr, "-p", "tcp", "--dport", str(port), "-j", "ACCEPT"])
        subprocess.check_call(["iptables", "-A", "DOCKER_INGRESS_CTL", "-d", subnet, "-j", "DROP"])
    elif ingress == "block":
        subprocess.check_call(["iptables", "-A", "DOCKER_INGRESS_CTL", "-d", subnet, "-j", "DROP"])
PY
  echo "[synced] DOCKER_EGRESS_CTL & DOCKER_INGRESS_CTL"
}

firewall_down() {
  iptables -F DOCKER_EGRESS_CTL 2>/dev/null || true
  iptables -F DOCKER_INGRESS_CTL 2>/dev/null || true
  echo "[flushed] DOCKER_EGRESS_CTL & DOCKER_INGRESS_CTL"
}

case "$ACTION" in
  up)
    create_networks
    firewall_sync
    ;;
  firewall-sync)
    firewall_sync
    ;;
  firewall-down)
    firewall_down
    ;;
  status)
    docker network ls
    ;;
  verify)
    command -v ipset >/dev/null 2>&1 && ipset list -n || echo "ipset: not installed"
    iptables -S DOCKER_EGRESS_CTL 2>/dev/null || true
    iptables -S DOCKER_INGRESS_CTL 2>/dev/null || true
    ;;
  *)
    echo "Unknown action: $ACTION" >&2
    exit 1
    ;;
esac