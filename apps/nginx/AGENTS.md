# Nginx (`app/nginx/`)

Edge on `:443` (all interfaces on `wireguard_net` + `vault_net`).

| SNI | Mode | Upstream |
|-----|------|----------|
| `vault.test.lan` | TLS passthrough (`stream`) | `vault:8200` — trust **`app/vault/certs/ca.crt`** |
| `gitea.test.lan` | Terminate TLS (`http` on `127.0.0.1:8443`, routed via `stream` SNI) | `http://gitea:3000` on `vault_net` |
| `komodo.test.lan` | Terminate TLS (`http` on `127.0.0.1:8444`, routed via `stream` SNI) | `http://komodo-core:9120` on `vault_net` |

VPN path: CoreDNS → **`10.13.13.1`** (wg gateway); **socat** `:443` → nginx. Host (no VPN): `127.0.0.1:443` + `/etc/hosts` for `*.test.lan` → `127.0.0.1`, trust `make -C app/nginx ca`.

```bash
make -C app/nginx up
make -C app/nginx rebuild   # after Dockerfile / entrypoint / nginx.conf change
make -C app/nginx purge     # wipe nginx_ssl → regen lab TLS (gitea + komodo SAN) on next up
make -C app/nginx ca        # export nginx lab CA (trust for https://gitea.test.lan)
```

## Networks

| Interface | IP var | Network |
|-----------|--------|---------|
| Vault upstream | `NGINX_VAULT_IP` | `vault_net` |
| VPN / CoreDNS target | `NGINX_WG_IP` | `wireguard_net` |
| Edge (optional future) | `NGINX_IP` | `nginx_net` |

DNS: `vault.test.lan` → VPN gateway `10.13.13.1`; WireGuard socat forwards `:443` to this container (`NGINX_WG_IP`).