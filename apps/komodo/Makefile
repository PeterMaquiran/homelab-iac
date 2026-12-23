
COMPOSE := docker compose

.PHONY: up down purge

up:
	@$(ROOT)/scripts/app-require-render.sh komodo
	docker volume create komodo_mongo_data >/dev/null
	docker volume create komodo_mongo_config >/dev/null
	docker volume create komodo_keys >/dev/null
	docker volume create komodo_backups >/dev/null
	$(COMPOSE) up -d

down:
	$(COMPOSE) down

purge:
	$(COMPOSE) down --remove-orphans
	@for vol in komodo_mongo_data komodo_mongo_config komodo_keys komodo_backups; do \
		if docker volume inspect "$$vol" >/dev/null 2>&1; then \
			docker volume rm "$$vol"; \
		fi; \
	done