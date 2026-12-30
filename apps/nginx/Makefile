ENV_FILE ?= .env
COMPOSE := docker compose $(if $(wildcard $(ENV_FILE)),--env-file $(ENV_FILE),)
CONTAINER := nginx
SSL_VOLUME := nginx_ssl

.PHONY: up down logs purge ca pull certs reload

certs:
	@docker volume inspect $(SSL_VOLUME) >/dev/null 2>&1 || docker volume create $(SSL_VOLUME) >/dev/null
	@docker run --rm -v $(SSL_VOLUME):/certs alpine:3.22 sh -c \
		'[ -s /certs/fullchain.pem ] && [ -s /certs/privkey.pem ] && [ -s /certs/ca.crt ]' \
	|| { \
		d=$$(mktemp -d); trap 'rm -rf "$$d"' EXIT; \
		NGINX_SSL_DIR="$$d" ./scripts/gen-lab-certs.sh; \
		docker run --rm -v $(SSL_VOLUME):/certs -v "$$d":/src:ro alpine:3.22 cp -a /src/. /certs/; \
	}
	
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
	$(COMPOSE) down -v --remove-orphans
	@docker volume rm -f $(SSL_VOLUME) >/dev/null 2>&1 || true

logs:
	$(COMPOSE) logs -f --tail=100

ca:
	@docker run --rm -v $(SSL_VOLUME):/ssl:ro alpine:3.22 cat /ssl/ca.crt