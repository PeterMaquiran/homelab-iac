# Ansible Baseline Documentation

Roles-based Ansible baseline for provisioning, hardening, and managing encrypted LUKS2 storage across Ubuntu Server nodes, with separate `staging` and `production` inventories and explicit, fail-fast host definitions.

## Quick Links

- [Architecture & Directory Layout](./architecture.md)
- [Operator Runbook](./runbook.md)

## Bootstrapping the Repo

Initialize your local environment file and install required Ansible collections before running playbooks:

```sh
make env-init
ansible-galaxy collection install -r collections/requirements.yml