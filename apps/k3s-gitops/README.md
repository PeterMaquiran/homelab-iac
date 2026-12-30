# k3s GitOps baseline

    git push (app) -> Gitea runner: build, push image, commit new tag to this repo
    Argo CD        -> sees the commit, updates k3s
    Vault          -> External Secrets -> Kubernetes Secrets (nothing secret in Git)

## Before you start
- Ansible on your Mac, SSH + passwordless sudo to the node (or add `-K`). Node is Debian/Ubuntu.
- Gitea and Vault reachable on the node IP (443 and 8200), with TLS signed by `ca_file`.
- Docker networks must not overlap 10.42.0.0/16 or 10.43.0.0/16.
- Runner job containers must resolve the Gitea name (runner `container.options: --add-host=gitea.test.lan:NODE_IP` if not).
- If a firewall is on: allow pods (10.42.0.0/16) to reach 6443, 443, 8200; allow Vault's container to reach 6443.
- Edit `ansible/inventories/production/` and `ansible/playbooks/group_vars/all.yml`. If your names differ from `gitea.test.lan` or `homelab/...`,
  also replace them in `gitops/` and `example-app/`.

## Run
1. Create Gitea repo `homelab/k3s-gitops` and push this folder to `main`.
2. `cp .env.example .env.local` and fill it in (Gitea token: repository read only).
3. `make ping`, then `make up`.
4. `make seed` (token with `read:package`).
5. Create repo `homelab/demo` from `example-app/`. Add Actions secrets:
   `CI_USER`, `CI_TOKEN` (package write + write to both repos), `CA_CERT_B64` (`base64 < ca-chain.pem`).
6. Push. Watch with `make status`, or `make password` + `make ui`.

The demo shows ImagePullBackOff until step 6 has pushed the first image.
Argo CD polls Git every few minutes; `make sync` forces it.

## Local mode
    make up LOCAL=1                     # macOS (k3d, k3s inside Docker)
    make up LOCAL=1 BECOME_FLAGS=-K     # local Ubuntu (asks for your sudo password)
    make up                             # remote Ubuntu over SSH

macOS needs Docker running and `brew install k3d kubectl`. Add `LOCAL=1` to every target.
This assumes Gitea (443) and Vault (8200) run in Docker on the Mac and their names resolve there.
Your runner's Docker also needs the CA in `~/.docker/certs.d/gitea.test.lan/ca.crt`.
`make down LOCAL=1` stops the cluster. Remove it with `k3d cluster delete homelab`.

## Day 2
- Deploy: push to the app repo. Roll back: `git revert` the deploy commit here.
- Upgrade: change the pinned version, one k3s minor at a time, after `make snapshot`.
- New app: copy `gitops/workloads/demo` and `gitops/apps/demo.yaml`.

## Production checklist (not done by this baseline)
- One node is not highly available. HA needs 3 server nodes.
- Copy etcd snapshots **and** `/var/lib/rancher/k3s/server/token` off the node; test a restore.
  Persistent volumes need their own backup.
- Use an admin-limited Vault token for `make vault`, not root.
- All labelled namespaces share `k8s/apps/*`. Give each team its own role and SecretStore.
- Protect `main` on this repo and let only the CI user push directly.
- A runner with the Docker socket is effectively root on its host: run only trusted repos.
- Later: ingress + Keycloak SSO for Argo CD, NetworkPolicies, monitoring.
