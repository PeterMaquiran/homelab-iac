ENV_FILE ?= .env
COMPOSE := docker compose $(if $(wildcard $(ENV_FILE)),--env-file $(ENV_FILE),)
CONTAINER := nginx
export HOST_DIR ?= $(CURDIR)

.PHONY: up down logs purge ca pull certs reload

certs:
	NGINX_SSL_DIR=./certs ./scripts/gen-lab-certs.sh

# Copies nginx.conf in and reloads. The container stays up unless the compose file changed.
reload: certs
	$(COMPOSE) up --no-start
	@set -e; \
	if [ "$$(docker inspect -f '{{.State.Running}}' $(CONTAINER))" = true ]; then \
		docker cp nginx.conf $(CONTAINER):/etc/nginx/nginx.conf.new; \
		docker exec $(CONTAINER) sh -c 'nginx -t -c /etc/nginx/nginx.conf.new && mv /etc/nginx/nginx.conf.new /etc/nginx/nginx.conf && nginx -s reload'; \
	else \
		docker cp nginx.conf $(CONTAINER):/etc/nginx/nginx.conf; \
		$(COMPOSE) start; \
	fi

up: reload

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
	@cat ./certs/ca.crt