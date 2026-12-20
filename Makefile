SHELL := /bin/bash
.DEFAULT_GOAL := help

CLUSTER    := platform
ACTIONLINT ?= actionlint

KUBECONFORM         ?= kubeconform
KUBECONFORM_VERSION := v0.8.0
K8S_VERSION         := 1.37.0
ARGOCD_VERSION      := 10.20.12

.PHONY: help init check cluster-up cluster-stop cluster-start cluster-delete argocd-install argocd-ui

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

init: ## Install the git hooks and kubeconform (needs Go)
	pre-commit install
	go install github.com/yannh/kubeconform/cmd/kubeconform@$(KUBECONFORM_VERSION)

check: ## Run every check that CI runs, except the secret scan
	yamllint --strict -c .yamllint.yml .
	$(ACTIONLINT)
	$(KUBECONFORM) -strict -summary -kubernetes-version $(K8S_VERSION) \
		-schema-location default \
		-schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
		apps argocd/apps

cluster-up: ## Create the local cluster
	k3d cluster create --config cluster/k3d.yaml

cluster-stop: ## Stop the cluster to free memory, keeping everything in it
	k3d cluster stop $(CLUSTER)

cluster-start: ## Start a stopped cluster
	k3d cluster start $(CLUSTER)

cluster-delete: ## Delete the cluster and everything in it
	k3d cluster delete $(CLUSTER)

argocd-install: ## Install or upgrade Argo CD
	helm upgrade --install argocd argo-cd --repo https://argoproj.github.io/argo-helm \
		--version $(ARGOCD_VERSION) --namespace argocd --create-namespace -f argocd/values.yaml

argocd-ui: ## Open the Argo CD dashboard on http://localhost:8081
	kubectl port-forward svc/argocd-server -n argocd 8081:80
