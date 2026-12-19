# Ansible Baseline Documentation

This scaffolds a roles-based Ansible baseline with separate `staging` and `production` inventories and environment-driven host definitions.

## Quick Links

- [Architecture & Directory Layout](./architecture.md)
- [Operator Runbook](./runbook.md)

## Bootstrapping the Repo

Run the idempotent scaffolding script from the parent folder (or pass a target path):

```sh
./init-ansible-layout.sh ./ansible