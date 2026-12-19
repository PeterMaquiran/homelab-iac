# Architecture & Directory Layout

## Tree Overview

```text
ansible/
├── ansible.cfg
├── collections/
│   └── requirements.yml
├── docs/
│   ├── README.md
│   ├── architecture.md
│   └── runbook.md
├── inventories/
│   ├── staging/
│   │   ├── hosts.yml
│   │   ├── group_vars/
│   │   └── host_vars/
│   └── production/
│       ├── hosts.yml
│       ├── group_vars/
│       └── host_vars/
├── playbooks/
│   ├── site.yml
│   └── smoke.yml
└── roles/
    ├── common/
    │   ├── defaults/main.yml
    │   ├── handlers/main.yml
    │   ├── tasks/main.yml
    │   └── templates/
    │       ├── motd.j2
    │       └── sshd_hardening.conf.j2
    └── webserver/
        ├── defaults/main.yml
        ├── handlers/main.yml
        ├── tasks/main.yml
        └── templates/
            ├── index.html.j2
            └── playground.conf.j2
```

## Inventory Pattern (`hosts.yml`)

Each environment (`staging` and `production`) uses the same host hierarchy while pulling SSH connection settings and defaults from environment variables (such as `.env.local` via `Makefile`):

```yaml
---
# One controller (your laptop or the "control" container) runs playbooks against all hosts here.
all:
  vars:
    ansible_user: "{{ lookup('env', 'ANSIBLE_SSH_USER') | default('ansible', true) }}"
    ansible_ssh_private_key_file: "{{ lookup('env', 'ANSIBLE_PRIVATE_KEY_HOST_PATH') | default('../../../ssh/ansible_control_ed25519', true) }}"
    lab_environment: "{{ lookup('env', 'LAB_ENVIRONMENT') | default('production', true) }}"
    app_name: "{{ lookup('env', 'APP_NAME') | default('ansible-playground', true) }}"
    app_owner: "{{ lookup('env', 'APP_OWNER') | default('ito', true) }}"
  children:
    managed:
      children:
        webservers:
          hosts:
            web01:
              ansible_host: "{{ lookup('env', 'WEB01_SSH_HOST') | default('127.0.0.1', true) }}"
              ansible_port: "{{ lookup('env', 'WEB01_SSH_PORT') | default('2221', true) }}"
            web02:
              ansible_host: "{{ lookup('env', 'WEB02_SSH_HOST') | default('127.0.0.1', true) }}"
              ansible_port: "{{ lookup('env', 'WEB02_SSH_PORT') | default('2222', true) }}"
```