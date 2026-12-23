# Komodo (`app/komodo/`)

Docker fleet UI (Core + Mongo + local Periphery) on **`vault_net`** (`KOMODO_IP`). UI: **`https://komodo.test.lan`** (nginx) or **`http://127.0.0.1:9120`** (direct).

## Secrets

| What | Where |
|------|--------|
| All keys | `make seed` → `secret/komodo` → tmpfs **`vault_render_komodo`** → `/run/vault-env/.env` in each service |

`scripts/entrypoint-env.sh` sources that file at container start. **No copy to `data/` or host disk** — render lives in RAM (tmpfs) and is gone when the vault stack / volume is gone.

Periphery unsets Core-only secrets after sourcing so JWT/DB creds are not in its process env.

## Ops

```bash
make seed
make up              # includes komodo when in APPS
make -C app/komodo purge   # drops mongo data — needed after DB password re-seed
```

Mongo applies `MONGO_INITDB_ROOT_*` only on a **fresh** data volume.

## Pitfalls

- **`hvs.…` seeder** for `make seed` (not `sha256:` accessor).
- `KOMODO_HOST` must be **`https://komodo.test.lan`** (not `:9120`) for login cookies behind nginx.
- Periphery mounts **docker.sock** — lab trust only.
- Agent template + volume **after** first `make seed` (unseeded template breaks shared vault-agent).

[docs/adding-an-app.md](../../docs/adding-an-app.md)
