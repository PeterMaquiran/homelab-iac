SHELL := /bin/bash
.DEFAULT_GOAL := help

COMPOSE ?= docker compose
SERVICE ?= backup
CONFIG  ?= /resticprofile/profiles.yaml
PROFILE ?= gitea
SNAP    ?= latest

B := \033[1m
G := \033[32m
Y := \033[33m
R := \033[31m
N := \033[0m

RP = $(COMPOSE) exec -T $(SERVICE) resticprofile --config $(CONFIG)

.PHONY: help init up down restart logs status doctor backup snapshots restore verify key shell menu

help: ## Show this help
	@printf "$(B)Backup stack$(N)  resticprofile + restic rest-server\n\n"
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z0-9_-]+:.*## / {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@printf "\nProfile: gitea\n"


up: ## Seed, build and start everything, wait until healthy
	@if [ -f .secrets/.changed ]; then $(COMPOSE) restart rest-server >/dev/null 2>&1 || true; rm -f .secrets/.changed; fi
	@$(COMPOSE) up -d --build --wait
	@$(MAKE) -s status

down: ## Stop the stack (repo data is kept)
	@$(COMPOSE) down

restart: ## Restart both services (needed after changing credentials)
	@$(COMPOSE) restart

logs: ## Follow recent logs
	@$(COMPOSE) logs -n 100 -f

status: ## Containers + scheduled jobs
	@$(COMPOSE) ps
	@$(RP) status

doctor: ## Health check: .env, config, containers, repo reachable
	@[ -f .env ] || { printf "$(R)x$(N) .env missing, run: make init\n"; exit 1; }
	@if grep -Eq '=(change-me)?$$' .env; then printf "$(Y)!$(N) fill these in .env:\n"; grep -E '=(change-me)?$$' .env | cut -d= -f1 | sed 's/^/    /'; else printf "$(G)ok$(N) .env complete\n"; fi
	@$(COMPOSE) config -q && printf "$(G)ok$(N) compose config valid\n"
	@$(COMPOSE) ps --status running --services | grep -qx rest-server && printf "$(G)ok$(N) rest-server running\n" || printf "$(R)x$(N) rest-server not running\n"
	@$(RP) --name gitea cat config >/dev/null && printf "$(G)ok$(N) repository reachable and decryptable\n" || printf "$(R)x$(N) cannot open repository\n"
	@$(RP) --name gitea ls latest 2>/dev/null | grep -q "bp/gitea/gitea.db" && printf "$(G)ok$(N) latest snapshot contains the Gitea database\n" || printf "$(R)x$(N) latest snapshot has NO database copy, run: make backup\n"

backup: ## Back up now.  make backup [PROFILE=gitea]
	@$(RP) --name $(PROFILE) backup

snapshots: ## List snapshots.  make snapshots
	@$(RP) --name $(PROFILE) snapshots

restore: ## Restore to ./restore/<name>, never live data.  make restore [SNAP=latest]
	@$(RP) --name $(PROFILE) restore $(SNAP)
	@printf "$(G)ok$(N) restored into ./restore/ (inspect, then copy into place yourself)\n"

verify: ## Integrity check, reads 10%% of repo data
	@$(RP) --name gitea check --read-data-subset=10%

key: ## Print the repo encryption key (store it in your password manager)
	@grep -E '^RESTIC_PASSWORD=' .env | cut -d= -f2-

shell: ## Shell inside the backup container
	@$(COMPOSE) exec $(SERVICE) /bin/sh

menu: ## Interactive menu
	@while true; do \
		printf "\n$(B)=== Backup & Restore ===$(N)\n  1) Backup now\n  2) Snapshots\n  3) Restore\n  4) Verify repo\n  5) Doctor\n  6) Logs\n  7) Start / rebuild\n  8) Stop\n  9) Shell\n  0) Exit\nSelect: "; \
		read -r c || exit 0; \
		case "$$c" in \
			1) $(MAKE) -s backup ;; \
			2) $(MAKE) -s snapshots ;; \
			3) printf "Snapshot ID [latest]: "; read -r s; $(MAKE) -s restore SNAP=$${s:-latest} ;; \
			4) $(MAKE) -s verify ;; \
			5) $(MAKE) -s doctor ;; \
			6) $(MAKE) -s logs ;; \
			7) $(MAKE) -s up ;; \
			8) $(MAKE) -s down ;; \
			9) $(MAKE) -s shell ;; \
			0) exit 0 ;; \
			*) printf "Invalid option\n" ;; \
		esac; \
	done

restore-inject: ## Stop, restore, inject, and start. make restore-inject SVC=gitea [SNAP=latest]
	@./restore-runner.sh "$(SVC)" "$(or $(SNAP),latest)"