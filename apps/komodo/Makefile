COMPOSE := docker compose

.PHONY: up down purge

up:
	docker volume create komodo_mongo_data >/dev/null
	docker volume create komodo_mongo_config >/dev/null
	docker volume create komodo_keys >/dev/null
	docker volume create komodo_backups >/dev/null
	$(COMPOSE) up -d mongo
	$(COMPOSE) up -d periphery
	$(COMPOSE) run --rm --no-deps --entrypoint /bin/sh periphery -c '\
		for i in $$(seq 1 30); do \
			[ -s /config/keys/periphery.pub ] && break; \
			sleep 1; \
		done'
	$(COMPOSE) up -d komodo-core

down:
	$(COMPOSE) down

purge:
	$(COMPOSE) down --remove-orphans
	rm -f komodo/keys/core.pq
	@for vol in komodo_mongo_data komodo_mongo_config komodo_keys komodo_backups; do \
		if docker volume inspect "$$vol" >/dev/null 2>&1; then \
			docker volume rm "$$vol"; \
		fi; \
	done