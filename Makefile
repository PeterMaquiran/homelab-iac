NET_SH  := ./infra/ansible/setup/roles/docker_networks/files/network.sh
NET_CFG := ./infra/network/networks.yml

.PHONY: vault-prepare

# Example only

vault-prepare-auto: ## run KMS -> Vault -> seed production preparation playbook
	@ansible-playbook playbooks/vault-prepare.yml

vault-prepare:
	@$(MAKE) -C apps/kms up
	@$(MAKE) -C apps/kms init

	@$(MAKE) -C apps/vault seal-token
	@$(MAKE) -C apps/vault up
	@$(MAKE) -C apps/vault init

seed: ## seed KV v2 from app/*/.env.seed (or .env.example fallback) via Ansible
	@if [ -z "$$VAULT_TOKEN" ]; then \
		[ ! -t 0 ] && { echo "VAULT_TOKEN is not set and no TTY is available." >&2; exit 1; }; \
		read -rsp "Seeder token: " t; echo; \
		[ -z "$$t" ] && { echo "Token cannot be empty." >&2; exit 1; }; \
		VAULT_TOKEN="$$t" ansible-playbook playbooks/seed-vault.yml; \
	else \
		ansible-playbook playbooks/seed-vault.yml; \
	fi

up:
	@$(MAKE) -C apps/kms up
	@$(MAKE) -C apps/vault up
	@$(MAKE) -C apps/gitea up
	@$(MAKE) -C apps/komodo up
	@$(MAKE) -C apps/nginx up
	@$(MAKE) -C apps/keycloak up

purge:
	@$(MAKE) -C apps/kms purge
	@$(MAKE) -C apps/vault purge
	@$(MAKE) -C apps/gitea purge
	@$(MAKE) -C apps/komodo purge
	@$(MAKE) -C apps/nginx purge
	@$(MAKE) -C apps/keycloak purge
	@$(MAKE) -C apps/observability purge

down:
	@$(MAKE) -C apps/kms down
	@$(MAKE) -C apps/vault down
	@$(MAKE) -C apps/gitea down
	@$(MAKE) -C apps/komodo down
	@$(MAKE) -C apps/nginx down
	@$(MAKE) -C apps/keycloak down

test-e2e: ## throwaway E2E: KMS -> seal_token -> Vault -> vault-agent check -> destroy
	@ansible-playbook tests/e2e-vault.yml
# ------------------------------------------------------------------------------
# Networking
# ------------------------------------------------------------------------------
network-up:
	./infra/network/manage.sh up
network-down:
	./infra/network/manage.sh down
network-status:
	./infra/network/manage.sh status