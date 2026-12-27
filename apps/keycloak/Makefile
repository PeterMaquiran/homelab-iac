SHELL := /bin/bash
.DEFAULT_GOAL := help

.PHONY: help certs up down logs status seal-token init purge

up: certs ## start vault + vault-agent stack
	docker compose up -d


down: ## stop vault stack
	docker compose down

purge: ## remove vault containers and volumes (DESTRUCTIVE)
	docker compose down -v

