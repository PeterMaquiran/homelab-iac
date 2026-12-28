ENV_FILE := $(wildcard .env.local)

.PHONY: config up down purge

config:
	docker compose $(if $(ENV_FILE),--env-file $(ENV_FILE)) config >/dev/null

up: config
	docker compose $(if $(ENV_FILE),--env-file $(ENV_FILE)) up -d

down:
	docker compose $(if $(ENV_FILE),--env-file $(ENV_FILE)) down

purge:
	docker compose $(if $(ENV_FILE),--env-file $(ENV_FILE)) down -v --remove-orphans