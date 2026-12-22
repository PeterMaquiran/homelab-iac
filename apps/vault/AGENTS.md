# Vault stack (`app/vault/`)

## Secrets flow (all apps)

```text
app/<name>/.env.example → make seed → KV secret/<name>
  → vault-agent (config/agent-shared.hcl) → tmpfs vault_render_<name>
  → app container: /run/vault-env/.env
```

## Commands

| Command | Notes |
|---------|--------|
| `make -C app/vault up` | KMS stand-in, Vault, agents, tmpfs volumes |
| `make -C app/vault init` | Once; recovery keys + **seeder token** |
| `make seed` (repo root) | Seeder `VAULT_TOKEN`; `FORCE=1` overwrite |
| `docker restart vault-agent` | After template change without re-seed |
| `make seed` | Refreshes `shared-agent` policy + restarts agent |
| `VAULT_TOKEN=<admin> make -C app/vault sync-cert-auth` | After `FORCE=1` cert regen only |

Check render: `docker run --rm -v vault_render_<app>:/r:ro alpine cat /r/.env`

## Key files

- `docker-compose.yml` — vault-kms, vault, agents, tmpfs volumes
- `config/agent-shared.hcl` — cert auth + per-app templates
- `policies/shared-agent.hcl` — KV read for rendered apps
- `config/vault.hcl` — transit seal → `vault-kms` (lab only)
- `scripts/gen-certs.sh`, `cert-auth.manifest` — mTLS / cert auth

## Pitfall

Template for an **unseeded** app breaks the **shared** agent for every app. Order: `.env.example` → `make seed` → template + volume → restart agent.

Repo checklist: [docs/adding-an-app.md](../../docs/adding-an-app.md).

## Security (lab)

Auto-unseal uses **`vault-kms`** (transit stand-in), not cloud KMS. KMS init material and auto-unseal token live in Docker volumes — acceptable for local lab only. Main Vault recovery keys are shown once at init and are not stored on disk.

Full lab threat model and other topics (TLS, tokens, tmpfs, shared agent): [docs/security-lab.md](../../docs/security-lab.md).