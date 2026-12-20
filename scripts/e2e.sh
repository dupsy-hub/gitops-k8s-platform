#!/usr/bin/env bash
# Builds the whole platform on a new cluster from one Git revision, and checks
# that it works. Runs in CI. Do not run it against a cluster you want to keep.
#
# Usage: scripts/e2e.sh REVISION
set -euo pipefail

revision=${1:?usage: e2e.sh REVISION}
cd "$(dirname "$0")/.."

show_state() {
  echo "==> Failed. State of the cluster:"
  kubectl get applications -n argocd || true
  kubectl get pods -A || true
  kubectl get applications -n argocd \
    -o jsonpath='{range .items[*]}{.metadata.name}{": "}{.status.operationState.message}{"\n"}{end}' || true
  kubectl get events -A --field-selector type=Warning --sort-by=.lastTimestamp | tail -20 || true
}
trap show_state ERR

# Waits until a command succeeds: retry SECONDS COMMAND...
retry() {
  local deadline=$((SECONDS + $1))
  shift
  until "$@"; do
    ((SECONDS < deadline)) || { echo "Timed out: $*" >&2; return 1; }
    sleep 3
  done
}

healthy() {
  [ "$(kubectl get application "$1" -n argocd \
    -o jsonpath='{.status.sync.status} {.status.health.status}')" = "Synced Healthy" ]
}

mounted_password() {
  [ "$(kubectl exec -n demo deploy/demo -- cat /var/run/secrets/demo/password 2>/dev/null)" = "$1" ]
}

echo "==> Vault key and Argo CD"
make vault-key argocd-helm

echo "==> Every app, from revision $revision"
for file in argocd/apps/*.yaml; do
  sed "s#targetRevision: main#targetRevision: $revision#" "$file" | kubectl apply -f -
done
for app in argocd cert-manager cert-manager-issuers openbao external-secrets secret-store; do
  retry 420 healthy "$app"
  echo "$app is Synced and Healthy"
done

echo "==> A password reaches the app"
printf 'first-value' | scripts/secret-set.sh demo/app password
retry 240 healthy demo
retry 180 mounted_password first-value

echo "==> The vault unlocks itself after a restart"
kubectl delete pod openbao-0 -n openbao
kubectl wait pod/openbao-0 -n openbao --for=create --timeout=60s
kubectl wait pod/openbao-0 -n openbao --for=condition=Ready --timeout=120s

echo "==> A changed password arrives by itself"
printf 'second-value' | scripts/secret-set.sh demo/app password
retry 300 mounted_password second-value

echo "==> The demo app answers over HTTPS with a certificate from our CA"
ca=$(mktemp)
kubectl get secret local-ca -n cert-manager -o jsonpath='{.data.tls\.crt}' | base64 -d >"$ca"
retry 60 curl -fsS -o /dev/null --cacert "$ca" \
  --resolve demo.localhost:8443:127.0.0.1 https://demo.localhost:8443

kubectl get applications -n argocd
kubectl top pods -A --sort-by=memory | head -15 || true
echo "==> All checks passed"
