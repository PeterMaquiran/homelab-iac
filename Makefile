.PHONY: vault-prepare

# Example only
vault-prepare:
	@$(MAKE) -C apps/kms up
	@$(MAKE) -C apps/kms init

	@$(MAKE) -C apps/vault certs
	@$(MAKE) -C apps/vault seal-token
	@$(MAKE) -C apps/vault up
	@$(MAKE) -C apps/vault init

purge:
	@$(MAKE) -C apps/kms purge
	@$(MAKE) -C apps/vault purge

test-e2e: ## throwaway E2E: KMS -> seal_token -> Vault -> vault-agent check -> destroy
	@ansible-playbook tests/e2e-vault.yml