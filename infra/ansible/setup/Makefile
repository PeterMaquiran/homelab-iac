SHELL := /bin/sh
.DEFAULT_GOAL := help
-include .env.local
INVENTORY := inventories/$(ENV)/hosts.yml

export

.PHONY: help env-init inv check lint smoke apply prod-check prod-apply

define require_sock
	@test -S "$(SSH_AUTH_SOCK)" || { echo "Missing agent socket: $(SSH_AUTH_SOCK)"; exit 1; }
endef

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
	$(call require_sock)
	$(MAKE) ENV=production check

prod-apply: ## Apply baseline playbook to production
	$(call require_sock)
	$(MAKE) ENV=production apply