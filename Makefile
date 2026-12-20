SHELL := /bin/bash
.DEFAULT_GOAL := help

CLUSTER    := platform
ACTIONLINT ?= actionlint

.PHONY: help init check cluster-up cluster-stop cluster-start cluster-delete

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

init: ## Install the git hooks
	pre-commit install

check: ## Run every check that CI runs, except the secret scan
	yamllint --strict -c .yamllint.yml .
	$(ACTIONLINT)

cluster-up: ## Create the local cluster
	k3d cluster create --config cluster/k3d.yaml

cluster-stop: ## Stop the cluster to free memory, keeping everything in it
	k3d cluster stop $(CLUSTER)

cluster-start: ## Start a stopped cluster
	k3d cluster start $(CLUSTER)

cluster-delete: ## Delete the cluster and everything in it
	k3d cluster delete $(CLUSTER)
