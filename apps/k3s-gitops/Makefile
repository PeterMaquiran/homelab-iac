LOCAL        ?=
BECOME_FLAGS ?=
ENV          ?= production
OS           := $(shell uname -s)
ifeq ($(LOCAL),1)
ENV          := $(if $(filter Darwin,$(OS)),local-k3d,local)
endif

INV      := inventories/$(ENV)/hosts.yml
PLAY      = cd ansible && ansible-playbook -i $(INV) $(BECOME_FLAGS)
NODE      = cd ansible && ansible -i $(INV) k3s_server -b $(BECOME_FLAGS)
KC       := /usr/local/bin/k3s kubectl
CA_FILE  := $(abspath /tmp/nginx-ca.crt)
CA_VOLUME ?= nginx_ssl

-include .env.local
CA       ?= $(CA_FILE)
export CA GITEA_USER GITEA_TOKEN VAULT_TOKEN VAULT_SEED_TOKEN VAULT_BOOTSTRAP_TOKEN

.DEFAULT_GOAL := help
.PHONY: help ping ca-export ca-clean k3s bootstrap vault seed up status sync ui password snapshot check down

help: ## Show targets
	@grep -E '^[a-z0-9-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-10s %s\n",$$1,$$2}'

ping: ## Test connection + sudo
	$(NODE) -m ping

check: ## Ansible syntax check
	$(PLAY) --syntax-check playbooks/k3d.yml playbooks/k3s.yml playbooks/bootstrap.yml playbooks/vault.yml playbooks/seed.yml

ca-export: ## Export nginx_ssl CA to $(CA_FILE)
	@mkdir -p "$(dir $(CA_FILE))"
	@docker run --rm -v "$(CA_VOLUME):/ssl:ro" alpine:3.22 cat /ssl/ca.crt > "$(CA_FILE)"
	@test -s "$(CA_FILE)"

ca-clean: ## Remove exported CA file
	@rm -f "$(CA_FILE)"

k3s: ca-export ## Install/upgrade the cluster
ifeq ($(ENV),local-k3d)
	$(PLAY) playbooks/k3d.yml
else
	$(PLAY) playbooks/k3s.yml
endif

bootstrap: ca-export ## Install Argo CD and the root app (needs GITEA_USER, GITEA_TOKEN)
	$(PLAY) playbooks/bootstrap.yml

vault: ca-export ## Connect Vault to the cluster (needs VAULT_TOKEN)
	$(PLAY) playbooks/vault.yml

seed: ## Write demo registry credentials to Vault (prompts)
	$(PLAY) playbooks/seed.yml

up: ca-export k3s bootstrap vault ## Full baseline

ifeq ($(ENV),local-k3d)
KC  := kubectl --context k3d-homelab
RUN  = sh -c
else
RUN  = $(NODE) -m shell -a
endif

status: ## Nodes, apps, secrets, pods
	$(RUN) '$(KC) get nodes; $(KC) -n argocd get applications; $(KC) get clustersecretstore,externalsecret -A; $(KC) get pods -A'

sync: ## Refresh from Git now
	$(RUN) '$(KC) -n argocd annotate application --all argocd.argoproj.io/refresh=normal --overwrite'

password: ## Initial Argo CD admin password
	$(RUN) '$(KC) -n argocd get secret argocd-initial-admin-secret -o jsonpath={.data.password} | base64 -d'

UI_CMD = $(KC) -n argocd port-forward svc/argocd-server 8443:443

ui: ## Argo CD at https://localhost:8443
ifeq ($(ENV),local-k3d)
	$(UI_CMD)
else ifeq ($(ENV),local)
	sudo $(UI_CMD)
else
	ssh -t -L 8443:127.0.0.1:8443 $(SSH) sudo $(UI_CMD)
endif

snapshot: ## Take an etcd snapshot (Ubuntu only)
ifeq ($(ENV),local-k3d)
	@echo "No etcd snapshots on k3d; recreate the cluster from Git."
else
	$(NODE) -m command -a '/usr/local/bin/k3s etcd-snapshot save'
endif

down: ## Stop the Mac cluster (LOCAL=1)
	k3d cluster stop homelab


down: ## Stop the Mac cluster
	k3d cluster stop $(CLUSTER)

destroy: ## Delete the Mac cluster
	k3d cluster delete $(CLUSTER)