SHELL := /bin/sh
.DEFAULT_GOAL := help
-include .env.local

ENV              ?= staging
INVENTORY        := inventories/$(ENV)/hosts.yml
ANSIBLE_PLAYBOOK ?= ansible-playbook
EXTRA_ARGS       ?=
HOST_OVERRIDE    ?=
LOCAL            ?= 0
BECOME_FLAGS     ?=

export

define require_sock
	@if [ "$(LOCAL)" != "1" ]; then \
		test -S "$${SSH_AUTH_SOCK:-}" || { echo "Missing agent socket: $${SSH_AUTH_SOCK:-<unset>}"; exit 1; }; \
	fi
endef

define run_play
	$(call require_sock)
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) $(1) \
		$(if $(LIMIT),--limit "$(LIMIT)",) \
		$(if $(HOST_OVERRIDE),-e "@$(HOST_OVERRIDE)",) \
		$(BECOME_FLAGS) $(EXTRA_ARGS)
endef

.PHONY: help env-init inv check smoke apply komodo webhooks rotate-token sync-repos prod-check prod-apply

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z0-9_-]+:.*?## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

env-init: ## Create .env.local from .env.example if missing
	@if [ ! -f .env.local ]; then cp .env.example .env.local && echo "Created .env.local"; else echo ".env.local already exists"; fi

inv: ## Print resolved inventory for ENV (default: staging)
	ansible-inventory -i $(INVENTORY) --playbook-dir playbooks --list

check: ## Syntax check and dry-run diff for ENV
	$(call run_play,playbooks/site.yml --syntax-check)
	$(call run_play,playbooks/site.yml --check --diff)

smoke: ## Run connectivity smoke check for ENV
	$(call run_play,playbooks/smoke.yml)

apply: ## Apply baseline playbook to ENV
	$(call run_play,playbooks/site.yml)

komodo: ## Register repos and webhooks in Komodo
	$(call run_play,playbooks/komodo.yml)

webhooks: ## Configure Komodo webhooks only
	$(call run_play,playbooks/komodo.yml -e komodo_sync_repos=false)

rotate-token: ## Rotate the server user's Gitea token
	$(call run_play,playbooks/rotate_token.yml)

sync-repos: ## Push local app directories to Gitea
	$(call run_play,playbooks/sync_repos.yml)

prod-check: ## Dry-run diff against production
	$(MAKE) ENV=production check

prod-apply: ## Apply baseline playbook to production
	$(MAKE) ENV=production apply
