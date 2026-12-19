#!/usr/bin/env sh
set -eu

ROOT_DIR="${1:-.}"

DIRS="
$ROOT_DIR/collections
$ROOT_DIR/inventories/staging/group_vars
$ROOT_DIR/inventories/staging/host_vars
$ROOT_DIR/inventories/production/group_vars
$ROOT_DIR/inventories/production/host_vars
$ROOT_DIR/playbooks
$ROOT_DIR/roles/common/defaults
$ROOT_DIR/roles/common/handlers
$ROOT_DIR/roles/common/tasks
$ROOT_DIR/roles/common/templates
$ROOT_DIR/roles/webserver/defaults
$ROOT_DIR/roles/webserver/handlers
$ROOT_DIR/roles/webserver/tasks
$ROOT_DIR/roles/webserver/templates
"

for dir in $DIRS; do
  mkdir -p "$dir"
done

write_if_missing() {
  target="$1"
  if [ -e "$target" ]; then
    return 0
  fi
  cat > "$target"
}

write_hosts_yml() {
  target="$1"
  env_name="$2"
  write_if_missing "$target" <<EOF
---
# One controller (your laptop or the "control" container) runs playbooks against all hosts here.
all:
  vars:
    ansible_user: "{{ lookup('env', 'ANSIBLE_SSH_USER') | default('ansible', true) }}"
    ansible_ssh_private_key_file: "{{ lookup('env', 'ANSIBLE_PRIVATE_KEY_HOST_PATH') | default('../../../ssh/ansible_control_ed25519', true) }}"
    lab_environment: "{{ lookup('env', 'LAB_ENVIRONMENT') | default('${env_name}', true) }}"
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
EOF
}

write_if_missing "$ROOT_DIR/ansible.cfg" <<'EOF'
[defaults]
roles_path = roles
collections_path = collections
interpreter_python = auto_silent
host_key_checking = False
retry_files_enabled = False
callbacks_enabled = profile_tasks
EOF

write_if_missing "$ROOT_DIR/collections/requirements.yml" <<'EOF'
---
collections: []
EOF

write_hosts_yml "$ROOT_DIR/inventories/staging/hosts.yml" "staging"
write_hosts_yml "$ROOT_DIR/inventories/production/hosts.yml" "production"

write_if_missing "$ROOT_DIR/playbooks/site.yml" <<'EOF'
---
- name: Apply server baseline
  hosts: managed
  gather_facts: true
  roles:
    - common
EOF

write_if_missing "$ROOT_DIR/playbooks/smoke.yml" <<'EOF'
---
- name: Smoke check managed hosts
  hosts: managed
  gather_facts: false
  tasks:
    - name: Verify SSH reachability
      ansible.builtin.ping:
EOF

write_if_missing "$ROOT_DIR/roles/common/defaults/main.yml" <<'EOF'
---
common_packages:
  - curl
  - git
  - htop
EOF

write_if_missing "$ROOT_DIR/roles/common/handlers/main.yml" <<'EOF'
---
- name: Reload sshd check
  ansible.builtin.command:
    cmd: sshd -t
  changed_when: false
EOF

write_if_missing "$ROOT_DIR/roles/common/tasks/main.yml" <<'EOF'
---
- name: Install baseline packages
  ansible.builtin.package:
    name: "{{ common_packages }}"
    state: present
  become: true

- name: Render MOTD
  ansible.builtin.template:
    src: motd.j2
    dest: /etc/motd
    mode: "0644"
  become: true
  notify: Reload sshd check
EOF

write_if_missing "$ROOT_DIR/roles/common/templates/motd.j2" <<'EOF'
{{ app_name }} ({{ lab_environment }}) - {{ inventory_hostname }}
Owner: {{ app_owner }}
EOF

# Keep remaining starter/placeholder files non-destructive
EMPTY_FILES="
$ROOT_DIR/inventories/staging/group_vars/all.yml
$ROOT_DIR/inventories/staging/group_vars/webservers.yml
$ROOT_DIR/inventories/staging/host_vars/web01.yml
$ROOT_DIR/inventories/staging/host_vars/web02.yml
$ROOT_DIR/inventories/production/group_vars/all.yml
$ROOT_DIR/inventories/production/group_vars/webservers.yml
$ROOT_DIR/inventories/production/host_vars/web01.yml
$ROOT_DIR/inventories/production/host_vars/web02.yml
$ROOT_DIR/roles/common/templates/sshd_hardening.conf.j2
$ROOT_DIR/roles/webserver/defaults/main.yml
$ROOT_DIR/roles/webserver/handlers/main.yml
$ROOT_DIR/roles/webserver/tasks/main.yml
$ROOT_DIR/roles/webserver/templates/index.html.j2
$ROOT_DIR/roles/webserver/templates/playground.conf.j2
"

for file in $EMPTY_FILES; do
  if [ ! -e "$file" ]; then
    : > "$file"
  fi
done

printf 'Ansible layout and starter files initialized under %s\n' "$ROOT_DIR"