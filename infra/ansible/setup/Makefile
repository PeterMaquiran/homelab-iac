SHELL := /bin/sh
.DEFAULT_GOAL := help
-include .env.local

ENV              ?= staging
INVENTORY        := inventories/$(ENV)/hosts.yml
ANSIBLE_PLAYBOOK ?= ansible-playbook
EXTRA_ARGS       ?=
HOST_OVERRIDE    ?=

export

define require_sock
	@test -S "$(SSH_AUTH_SOCK)" || { echo "Missing agent socket: $(SSH_AUTH_SOCK)"; exit 1; }
endef

define run_play
	$(call require_sock)
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) $(1) \
		$(if $(LIMIT),--limit "$(LIMIT)",) \
		$(if $(HOST_OVERRIDE),-e "@$(HOST_OVERRIDE)",) \
		$(BECOME_FLAGS) $(EXTRA_ARGS)
endef

.PHONY: help env-init inv check smoke apply prod-check prod-apply \
	storage unlock lock net-up net-sync net-status net-verify

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z0-9_-]+:.*?## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

env-init: ## Create .env.local from .env.example if missing
	@if [ ! -f .env.local ]; then cp .env.example .env.local && echo "Created .env.local"; else echo ".env.local already exists"; fi

inv: ## Print resolved inventory for ENV (default: staging)
	ansible-inventory -i $(INVENTORY) --list

check: ## Syntax check and dry-run diff for ENV
	$(call require_sock)
	ansible-playbook -i $(INVENTORY) playbooks/site.yml --syntax-check
	ansible-playbook -i $(INVENTORY) playbooks/site.yml --check --diff

smoke: ## Run connectivity smoke check for ENV
	$(call require_sock)
	ansible-playbook -i $(INVENTORY) playbooks/smoke.yml

apply: ## Apply baseline playbook to ENV
	$(call require_sock)
	ansible-playbook -i $(INVENTORY) playbooks/site.yml $(if $(LIMIT),--limit "$(LIMIT)",) $(BECOME_FLAGS)

prod-check: ## Dry-run diff against production
	$(MAKE) ENV=production check

prod-apply: ## Apply baseline playbook to production
	$(MAKE) ENV=production apply

storage: ## One-time: create image -> LUKS -> ext4 -> mount -> service dirs
	@test -n "$(LIMIT)" || (echo "Set LIMIT=<host> for storage" && exit 1)
	$(call run_play,playbooks/luks.yml -e luks_action=provision -e luks_data_confirm_provision=true)

unlock: ## After every reboot: open + mount
	$(call run_play,playbooks/luks.yml -e luks_action=unlock)

lock: ## Unmount + close (stop containers first)
	$(call run_play,playbooks/luks.yml -e luks_action=lock)

net-up: ## Create docker subnets + sync DOCKER_EGRESS_CTL / DOCKER_INGRESS_CTL
	$(call require_sock)
	$(call run_play,playbooks/networks.yml -e docker_networks_action=up)

net-sync: ## Atomically rebuild firewall chains from networks.yml
	$(call run_play,playbooks/networks.yml -e docker_networks_action=firewall-sync)

net-status: ## Show docker network state and policies
	$(call run_play,playbooks/networks.yml -e docker_networks_action=status)

net-verify: ## Show capabilities, iptables chains, and ipsets
	$(call run_play,playbooks/networks.yml -e docker_networks_action=verify)