# Keycloak groups → Gitea teams

People sign in to Gitea with Keycloak. This map decides which Gitea teams each Keycloak group joins. It lives in the `MAP` variable in `scripts/setup-keycloak-auth.sh`.

```json
{
  "/platform-admins": {"homelab": ["Owners", "infra"]},
  "/engineering/sre": {"homelab": ["infra"]},
  "/engineering/devops": {"homelab": ["infra"]},
  "/engineering/developers": {"homelab": ["developers"]},
  "/engineering/developers/tech-leads": {"homelab": ["developers"]},
  "/security": {"homelab": ["reviewers"]},
  "/external/auditors": {"homelab": ["reviewers"]}
}
```

Each line reads: `"<Keycloak group path>": {"<Gitea organization>": ["<team>"]}`.

## Access

| Keycloak group | Gitea teams | Access |
|---|---|---|
| `/platform-admins` | `Owners`, `infra` | Full control (also Gitea site admin, set by `--admin-group`) |
| `/engineering/sre`, `/engineering/devops` | `infra` | Write to the infra repos |
| `/engineering/developers`, `.../tech-leads` | `developers` | Write to the listed code repos |
| `/security`, `/external/auditors` | `reviewers` | Read the infra repos |

Infra repos: `gitea`, `komodo`, `nginx`, `vault`, `wireguard`.

A group that isn't listed gets no team. Signing in at all requires the `gitea` client role `access`.

## Where each part is defined

| Part | File |
|---|---|
| Groups and users | Keycloak (realm JSON or admin console) |
| Group to team | `scripts/setup-keycloak-auth.sh` |
| Team permissions and repos | `playbooks/group_vars/all/gitea.yml` |

## Apply

1. Create the teams and assign repos:

       make apply

2. On the Gitea host, store the map in Gitea:

       KC_REALM_URL=https://<keycloak>/realms/infra \
       GITEA_OIDC_CLIENT_SECRET=<secret> \
       bash scripts/setup-keycloak-auth.sh

Rerun step 2 when the map, the client secret or the Keycloak address changes.

## Changing access

- **Add a person:** add them to a group in Keycloak. It applies at their next Gitea login.
- **Add a mapping:** use the full group path, make sure the team exists in `gitea.yml`, then run both steps.
- **Remove access now:** remove them from the Keycloak group and from the team in the Gitea UI.
- **Offboard:** disable them in Keycloak, add their Gitea username to `gitea_disabled_users`, and run `make apply`.

The realm import only runs when the realm doesn't exist yet. Later changes to groups or users must be made in the Keycloak console.

Anyone who can edit group membership in Keycloak controls access to Gitea, so keep `user-admins` small.