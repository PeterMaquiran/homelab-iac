COMPOSE := docker compose --env-file .env.example
KMS_CACERT ?= /certs/ca.crt
KMS_CLIENT_CERT ?= /certs/kms-admin.crt
KMS_CLIENT_KEY ?= /certs/kms-admin.key
CERTS_DIR ?= ./certs
P12_OUT ?= $(CERTS_DIR)/kms-admin.p12
P12_NAME ?= vault-kms-admin

.PHONY: help certs p12 sync-vault-certs up init down purge logs status seal-token test

help:
	@echo "KMS: certs | p12 | sync-vault-certs | up | init | seal-token | down | purge | logs | status"

test: ## throwaway KMS: init + health check + destroy
	@ansible-playbook tests/kms.yml

certs: ## generate CA, server, and mTLS client certs
	@mkdir -p $(CERTS_DIR) ./runtime/token
	@chmod 0700 ./runtime/token 2>/dev/null || true
	@KMS_HOST_ADDR="$${KMS_HOST_ADDR:-vault-kms.vpn.internal}" \
		KMS_VPN_IP="$${KMS_VPN_IP:-}" \
		FORCE="$${FORCE:-0}" \
		bash scripts/gen-certs.sh $(CERTS_DIR)

p12: certs ## export kms-admin PKCS#12 bundle for browser mTLS login
	@for f in "$(CERTS_DIR)/kms-admin.key" "$(CERTS_DIR)/kms-admin.crt" "$(CERTS_DIR)/ca.crt"; do \
		test -f "$$f" || { echo "missing $$f" >&2; exit 1; }; \
	done
	@if [ -n "$${P12_PASS_FILE:-}" ]; then \
		openssl pkcs12 -export \
			-out "$(P12_OUT)" \
			-inkey "$(CERTS_DIR)/kms-admin.key" \
			-in "$(CERTS_DIR)/kms-admin.crt" \
			-certfile "$(CERTS_DIR)/ca.crt" \
			-name "$(P12_NAME)" \
			-passout "file:$(P12_PASS_FILE)"; \
	elif [ -n "$${P12_PASS:-}" ]; then \
		openssl pkcs12 -export \
			-out "$(P12_OUT)" \
			-inkey "$(CERTS_DIR)/kms-admin.key" \
			-in "$(CERTS_DIR)/kms-admin.crt" \
			-certfile "$(CERTS_DIR)/ca.crt" \
			-name "$(P12_NAME)" \
			-passout "pass:$(P12_PASS)"; \
	else \
		openssl pkcs12 -export \
			-out "$(P12_OUT)" \
			-inkey "$(CERTS_DIR)/kms-admin.key" \
			-in "$(CERTS_DIR)/kms-admin.crt" \
			-certfile "$(CERTS_DIR)/ca.crt" \
			-name "$(P12_NAME)"; \
	fi
	@chmod 0600 "$(P12_OUT)"

sync-vault-certs: certs ## copy KMS CA + vault mTLS client bundle into ../vault/certs
	@mkdir -p ../vault/certs
	@cp $(CERTS_DIR)/ca.crt ../vault/certs/kms-ca.crt
	@cp $(CERTS_DIR)/vault-kms-client.crt ../vault/certs/vault-kms-client.crt
	@cp $(CERTS_DIR)/vault-kms-client.key ../vault/certs/vault-kms-client.key
	@chmod 644 ../vault/certs/kms-ca.crt ../vault/certs/vault-kms-client.crt
	@chmod 600 ../vault/certs/vault-kms-client.key

up: sync-vault-certs ## certs + sync + start vault-kms
	@$(COMPOSE) up -d --remove-orphans

init: ## ONE-TIME: asks auto-unseal, prints keys + root token once, never stored
	@bash ./scripts/init-kms.sh

seal-token: ## print current transit seal token from /kms-token/token
	@docker exec vault-kms sh -c 'cat /kms-token/token 2>/dev/null || echo "missing"'

unseal: ## unseal vault-kms interactively (keys not stored)
	@bash ./scripts/unseal-kms.sh

down:
	@$(COMPOSE) down

purge: ## DESTROYS KMS data, keys, runtime dirs, and certs
	@$(COMPOSE) down -v
	@rm -rf certs runtime
	@rm -rf certs _vault_data

logs:
	@$(COMPOSE) logs -f --tail=100

status:
	@docker exec \
		-e VAULT_ADDR="https://127.0.0.1:8200" \
		-e VAULT_CACERT="$(KMS_CACERT)" \
		-e VAULT_CLIENT_CERT="$(KMS_CLIENT_CERT)" \
		-e VAULT_CLIENT_KEY="$(KMS_CLIENT_KEY)" \
		vault-kms vault status || true