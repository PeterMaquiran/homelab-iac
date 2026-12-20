COMMON WORKFLOWS (MAKEFILE)
===========================

All operational commands run through the Makefile and require an active SSH
agent socket (SSH_AUTH_SOCK).

SETUP & INVENTORY
-----------------
- env-init    : Create .env.local from .env.example if missing
                Example: make env-init

- inv         : Print resolved inventory for ENV
                Example: make ENV=staging inv

BASELINE & VALIDATION
---------------------
- smoke       : Verify SSH connectivity
                Example: make ENV=staging smoke

- check       : Syntax check and --check --diff dry run on site.yml
                Example: make ENV=staging check

- apply       : Apply baseline playbook (site.yml)
                Example: make ENV=production LIMIT=web01 apply

- prod-check  : Dry-run diff against production
                Example: make prod-check

- prod-apply  : Apply baseline playbook to production
                Example: make prod-apply

ENCRYPTED STORAGE (LUKS_DATA)
-----------------------------
- storage     : One-time LUKS2 image creation, format, mount, and service dirs
                (Requires LIMIT and explicit confirmation)
                Example: make ENV=production LIMIT=web01 storage

- unlock      : Open LUKS2 mapper and mount filesystem after reboot
                (Reads LUKS_DATA_PASSPHRASE from env or Vault file via EXTRA_ARGS)
                Example: make ENV=production LIMIT=web01 unlock

- lock        : Unmount filesystem and close LUKS2 mapper
                (Stop workloads using the mountpoint first)
                Example: make ENV=production LIMIT=web01 lock