ENV_FILE ?= .env
COMPOSE := docker compose $(if $(wildcard $(ENV_FILE)),--env-file $(ENV_FILE),)

.PHONY: up down logs purge ca pull certs reload

certs:
	NGINX_SSL_DIR=./certs ./scripts/gen-lab-certs.sh

up: certs
	$(COMPOSE) up -d

reload:
	./scripts/reload.sh

pull:
	$(COMPOSE) pull

down:
	$(COMPOSE) down

purge:
	$(COMPOSE) down -v
	rm -rf ./certs

logs:
	$(COMPOSE) logs -f --tail=100

ca:
	@if [ -s "./certs/ca.crt" ]; then \
		cat "./certs/ca.crt"; \
	else \
		docker cp nginx:/etc/nginx/ssl/ca.crt - 2>/dev/null || { echo "run make -C app/nginx up first" >&2; exit 1; }; \
	fi