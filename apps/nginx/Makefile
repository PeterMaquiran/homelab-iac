COMPOSE := docker compose $(if $(wildcard .env),--env-file .env,)

.PHONY: up down logs purge ca pull certs reload manual-reload

certs:
	@test -s ./certs/fullchain.pem -a -s ./certs/privkey.pem -a -s ./certs/ca.crt || NGINX_SSL_DIR=./certs ./scripts/gen-lab-certs.sh

up: certs
	@test -s ./nginx.conf || { echo "missing ./nginx.conf" >&2; exit 1; }
	$(COMPOSE) up -d --no-start
	docker cp ./nginx.conf nginx:/etc/nginx/nginx.conf
	$(COMPOSE) up -d
	docker exec nginx nginx -t

reload:
	NGINX_CONF_FILE=./nginx.conf NGINX_SSL_DIR=./certs ./scripts/reload.sh

manual-reload: certs
	@test -s ./nginx.conf || { echo "missing ./nginx.conf" >&2; exit 1; }
	docker cp ./nginx.conf nginx:/etc/nginx/nginx.conf
	docker exec nginx nginx -t
	docker exec nginx nginx -s reload

pull:
	$(COMPOSE) pull

down:
	$(COMPOSE) down

purge:
	$(COMPOSE) down -v --remove-orphans
	rm -rf ./certs

logs:
	$(COMPOSE) logs -f --tail=100

ca:
	@if [ -s ./certs/ca.crt ]; then \
		cat ./certs/ca.crt; \
	else \
		docker cp nginx:/etc/nginx/ssl/ca.crt - 2>/dev/null || { echo "run make -C app/nginx up first" >&2; exit 1; }; \
	fi