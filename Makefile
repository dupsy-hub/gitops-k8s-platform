SHELL := /bin/bash
.DEFAULT_GOAL := help

CLUSTER    := platform
ACTIONLINT ?= actionlint

KUBECONFORM         ?= kubeconform
KUBECONFORM_VERSION := v0.8.0
K8S_VERSION         := 1.37.0
# Read from the Application, so the version is written in one place only.
ARGOCD_VERSION      := $(shell awk '/chart: argo-cd/ {f=1} f && /targetRevision:/ {print $$2; exit}' argocd/apps/argocd.yaml)

.PHONY: help init check cluster-up cluster-stop cluster-start cluster-delete vault-key argocd-helm argocd-install argocd-ui secret-set prometheus-ui grafana-on grafana-off grafana-password release-watch

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

init: ## Install the git hooks and kubeconform (needs Go)
	pre-commit install
	go install github.com/yannh/kubeconform/cmd/kubeconform@$(KUBECONFORM_VERSION)

check: ## Run every check that CI runs, except the secret scan
	yamllint --strict -c .yamllint.yml .
	$(ACTIONLINT)
	$(KUBECONFORM) -strict -summary -kubernetes-version $(K8S_VERSION) \
		-schema-location default \
		-schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
		apps argocd/apps argocd/root.yaml

cluster-up: ## Create the local cluster
	k3d cluster create --config cluster/k3d.yaml

cluster-stop: ## Stop the cluster to free memory, keeping everything in it
	k3d cluster stop $(CLUSTER)

cluster-start: ## Start a stopped cluster
	k3d cluster start $(CLUSTER)

cluster-delete: ## Delete the cluster and everything in it
	k3d cluster delete $(CLUSTER)

vault-key: ## Create the key the vault unlocks itself with (once per cluster)
	scripts/vault-key.sh

# First install only. After that Argo CD manages itself.
argocd-helm:
	helm upgrade --install argocd argo-cd --repo https://argoproj.github.io/argo-helm \
		--version $(ARGOCD_VERSION) --namespace argocd --create-namespace -f argocd/values.yaml --wait

argocd-install: vault-key argocd-helm ## Set up a new cluster: Argo CD, then everything in Git
	kubectl apply -f argocd/root.yaml

argocd-ui: ## Open the Argo CD dashboard on http://localhost:8081
	kubectl port-forward svc/argocd-server -n argocd 8081:80

secret-set: ## Put the demo app's password in the vault (asks for it)
	@scripts/secret-set.sh demo/app password

prometheus-ui: ## Open Prometheus on http://localhost:9090
	kubectl port-forward svc/prometheus -n monitoring 9090:80

grafana-on: ## Start Grafana (needs about 500 MB of memory)
	kubectl scale deployment grafana -n monitoring --replicas=1
	kubectl rollout status deployment grafana -n monitoring --timeout=10m

grafana-off: ## Stop Grafana to free its memory
	kubectl scale deployment grafana -n monitoring --replicas=0

grafana-password: ## Show the Grafana password (user: admin)
	@kubectl get secret grafana-admin -n monitoring -o jsonpath='{.data.password}' | base64 -d; echo

release-watch: ## Watch a release of the demo app (Ctrl+C to stop)
	watch -n 2 'kubectl get rollout,analysisrun,pods -n demo'
