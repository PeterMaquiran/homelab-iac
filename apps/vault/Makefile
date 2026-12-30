SHELL := /bin/bash
.DEFAULT_GOAL := help

.PHONY: help certs up down logs status seal-token init root-token k3s-token purge token

help: ## show available targets
	@grep -E '^[a-zA-Z0-9_-]+:.*?##' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-14s %s\n", $$1, $$2}'

certs: ## generate Vault CA, server, and agent certs
	@bash scripts/gen-certs.sh

up: certs ## start vault + vault-agent stack
	docker compose up -d

seal-token: ## prompt for KMS transit seal token into tmpfs and restart vault
	@bash scripts/set-seal-token.sh

down: ## stop vault stack
	docker compose down

logs: ## tail vault and vault-agent logs
	docker compose logs -f --tail=200

status: ## check vault init & seal state
	@docker exec -e VAULT_ADDR="https://127.0.0.1:8200" -e VAULT_CACERT="/vault/certs/ca.crt" vault vault status

init: ## one-time vault initialization
	@bash scripts/init-vault.sh

root-token: ## prompt for recovery keys and print a new temporary root token
	@bash scripts/gen-root-token.sh

purge: ## remove vault containers and volumes (DESTRUCTIVE)
	docker compose down -v
	@rm -rf certs
	@rm -rf _vault_data

k3s-token: ## prompt for role (bootstrap|seed) and root token, then mint a Vault token
	@bash scripts/k3s/token.sh