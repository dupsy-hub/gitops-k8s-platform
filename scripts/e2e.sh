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

# Argo CD removes the annotation when it has compared the app with Git again.
refreshed() {
  [ -z "$(kubectl get application "$1" -n argocd \
    -o jsonpath='{.metadata.annotations.argocd\.argoproj\.io/refresh}')" ]
}

mounted_password() {
  [ "$(kubectl exec -n demo svc/demo -- cat /var/run/secrets/demo/password 2>/dev/null)" = "$1" ]
}

echo "==> Vault key and Argo CD"
make vault-key argocd-helm

# Asks Prometheus a question through Grafana, over HTTPS. Prints the values.
query() {
  curl -fsS --cacert "$ca" --resolve grafana.localhost:8443:127.0.0.1 \
    -u "admin:$grafana_password" --get --data-urlencode "query=$1" \
    https://grafana.localhost:8443/api/datasources/proxy/uid/prometheus/api/v1/query |
    jq -r '.data.result[].value[1]'
}

has_data() {
  [ -n "$(query "$1" 2>/dev/null)" ]
}

all_demo_pods_up() {
  [ "$(query 'count(up{namespace="demo"} == 1)' 2>/dev/null)" = 4 ]
}

rollout_field() {
  kubectl get rollout demo -n demo -o jsonpath="{.status.$1}"
}

rollout_is() {
  [ "$(rollout_field phase)" = "$1" ]
}

# Only pods of this version are left.
only_version() {
  [ "$(kubectl get pods -n demo -l app=demo \
    -o jsonpath='{range .items[*]}{.metadata.labels.rollouts-pod-template-hash}{"\n"}{end}' | sort -u)" = "$1" ]
}

released_after() {
  rollout_is Healthy && [ "$(rollout_field stableRS)" != "$1" ]
}

echo "==> Every app, from revision $revision"
for file in argocd/apps/*.yaml; do
  sed "s#targetRevision: main#targetRevision: $revision#" "$file" | kubectl apply -f -
done
for app in argocd cert-manager cert-manager-issuers openbao external-secrets secret-store \
  monitoring-config prometheus grafana argo-rollouts; do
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

echo "==> Memory without Grafana"
kubectl top pods -A --sort-by=memory

echo "==> Grafana switches on, and every panel of the dashboard has data"
make grafana-on
grafana_password=$(kubectl get secret grafana-admin -n monitoring -o jsonpath='{.data.password}' | base64 -d)
retry 180 all_demo_pods_up
curl -fsS -o /dev/null --cacert "$ca" --resolve grafana.localhost:8443:127.0.0.1 \
  -u "admin:$grafana_password" https://grafana.localhost:8443/api/dashboards/uid/platform
while IFS= read -r expression; do
  retry 120 has_data "$expression"
done < <(kubectl get configmap platform-dashboard -n monitoring -o jsonpath='{.data.platform\.json}' |
  jq -r '.panels[].targets[].expr')

echo "==> Argo CD leaves Grafana on, and it switches off again"
kubectl annotate application grafana -n argocd argocd.argoproj.io/refresh=hard --overwrite
retry 120 refreshed grafana
[ "$(kubectl get deployment grafana -n monitoring -o jsonpath='{.status.readyReplicas}')" = 1 ]
healthy grafana
retry 120 kubectl top pods -n monitoring -l app.kubernetes.io/name=grafana
make grafana-off
retry 60 healthy grafana

echo "==> A version that gives visitors errors is taken back by itself"
# Stands in for a merged pull request, so Argo CD must not undo it.
kubectl patch application demo -n argocd --type merge \
  -p '{"spec":{"syncPolicy":{"automated":{"selfHeal":false}}}}'
stable=$(rollout_field stableRS)
kubectl patch rollout demo -n demo --type json -p '[{"op": "add",
  "path": "/spec/template/spec/containers/0/env/-",
  "value": {"name": "PODINFO_RANDOM_ERROR", "value": "true"}}]'
retry 300 rollout_is Degraded
[ "$(rollout_field abort)" = true ]
[ "$(rollout_field stableRS)" = "$stable" ]
kubectl get analysisrun -n demo \
  -o jsonpath='{range .items[*]}{.status.phase}{": "}{.status.message}{"\n"}{end}'
retry 60 only_version "$stable"
for _ in {1..30}; do
  curl -fsS -o /dev/null --cacert "$ca" --resolve demo.localhost:8443:127.0.0.1 https://demo.localhost:8443
done

echo "==> A good version reaches everybody"
kubectl patch rollout demo -n demo --type json -p '[
  {"op": "remove", "path": "/spec/template/spec/containers/0/env/2"},
  {"op": "replace", "path": "/spec/template/spec/containers/0/env/1/value", "value": "#2e7d32"}]'
retry 400 released_after "$stable"
kubectl get rollout,analysisrun -n demo

kubectl get applications -n argocd
echo "==> All checks passed"
