# gitops-k8s-platform

A small Kubernetes platform where Git is the only way to make a change.
Argo CD watches this repository and keeps the cluster matching it: merging a
pull request deploys, and reverting a commit rolls back.

It runs on a laptop with k3d (k3s in Docker), so it costs nothing.

The platform is the project. The app on it is a ready-made demo
([podinfo](https://github.com/stefanprodan/podinfo)).

## What it does

- Argo CD manages itself and every other app from Git
- HTTPS certificates with cert-manager
- Secrets kept out of Git with OpenBao and External Secrets
- Metrics and a dashboard with Prometheus and Grafana
- Gradual releases with automatic rollback, using Argo Rollouts
- Every change is tested by building the whole platform from nothing

Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## Use it

Requirements: Docker, [k3d](https://k3d.io),
[kubectl](https://kubernetes.io/docs/tasks/tools/) and
[Helm](https://helm.sh/docs/intro/install/). About 4 GB of free
memory is recommended.

```bash
make cluster-up       # create the cluster
make argocd-install   # install Argo CD, which then deploys everything else
make secret-set       # put the demo app's password in the vault
make release-watch    # watch a release of the demo app
make prometheus-ui    # Prometheus on http://localhost:9090
make grafana-on       # start Grafana, which is off by default
make grafana-password # the Grafana password (user: admin)
make argocd-ui        # dashboard on http://localhost:8081
make cluster-stop     # free the memory, keep everything
make cluster-start    # carry on
make cluster-delete   # remove it completely
```

The cluster answers on `http://localhost:8080` and `https://localhost:8443`,
from this machine only. The demo app is on `https://demo.localhost:8443` and
Grafana on `https://grafana.localhost:8443`. Their certificates are signed by a
private CA inside the cluster, so browsers show a warning.

## How it fits together

```text
argocd/root.yaml ──watches──► argocd/apps/
                                ├─ argocd.yaml                 Argo CD itself
                                ├─ cert-manager.yaml           HTTPS certificates
                                ├─ cert-manager-issuers.yaml   the private CA
                                ├─ openbao.yaml                the vault
                                ├─ external-secrets.yaml       vault to Kubernetes
                                ├─ secret-store.yaml           connects the two
                                ├─ prometheus.yaml             collects metrics
                                ├─ grafana.yaml                charts, off by default
                                ├─ argo-rollouts.yaml          gradual releases
                                ├─ monitoring-config.yaml      dashboard, password
                                └─ demo.yaml                   the demo app
```

To add a tool, add a file to `argocd/apps/` and merge it. To upgrade Argo CD,
change its version in `argocd/apps/argocd.yaml`. To roll back, revert the
commit.

## Secrets

Git holds the name of each password, never its value:

```text
make secret-set ──writes──► OpenBao (vault)
                                 ▲ reads, every minute
apps/demo/external-secret.yaml ──► External Secrets ──► Kubernetes Secret ──► app
```

- Change a password with `make secret-set`. The running app gets the new
  value within a few minutes.
- External Secrets may only read, and only the demo app's path.
  `make secret-set` may only write. Both log in with short-lived Kubernetes
  tokens, and every access is logged.
- The vault sets itself up on first start and unlocks itself after a restart.

Known limits, acceptable on a laptop: the vault has one copy, uses plain HTTP
inside the cluster, and its unlock key is a Kubernetes Secret. In production,
use three copies, TLS, and a cloud key service such as AWS KMS.

## Monitoring

Prometheus collects metrics from the demo app and the cluster. The dashboard
in Grafana is a file in Git
([`dashboard.yaml`](apps/monitoring-config/dashboard.yaml)): traffic, errors
and response time of the demo app, and memory and CPU of the whole
platform. Grafana's password is generated inside the cluster.

It is cut down to fit a laptop. The first version used the full
kube-prometheus-stack chart, which added about 800 MB and was too much for a
machine with 8 GB. Now Prometheus is one small pod that keeps 6 hours of data
and only the metrics in use, and Grafana runs only when switched on. There are
no alerts.

## Releases

A new version of the demo app first gets 1 copy of 4, so about a quarter of the
visitors. Argo Rollouts then asks Prometheus 3 times how many of their requests
failed. Below 5% the release goes on to everybody. Otherwise all visitors go
back to the old version, without anybody doing anything.

To see it, set `PODINFO_RANDOM_ERROR` to `"true"` in
[`rollout.yaml`](apps/demo/rollout.yaml). About a third of the requests then
fail while the health checks still pass, so a normal Deployment would release it
to everybody. Git still holds the bad version afterwards and Argo CD shows the
app as Degraded, until the change is reverted.

This was also done for real: [#12](https://github.com/dupsy-hub/gitops-k8s-platform/pull/12)
released a broken version on purpose. Prometheus measured 17% failed requests,
and the version was taken back 60 seconds after the check began.
[#13](https://github.com/dupsy-hub/gitops-k8s-platform/pull/13) then put Git right.

The visitors are simulated by a small pod. With 4 copies and no traffic router,
the share of visitors is set by the number of copies, so it is approximate.

## Tests

Every pull request that changes the platform builds all of it on a temporary
cluster in GitHub Actions ([`e2e.yml`](.github/workflows/e2e.yml)). The test
sets a password, restarts the vault, changes the password, opens the demo app
over HTTPS, checks that every dashboard panel has data, and releases a bad and a
good version of the demo app.

## Repository layout

```text
cluster/             the local cluster (k3d)
argocd/              Argo CD settings, and the list of apps it manages
apps/                the Kubernetes files of each app
scripts/             vault key, setting secrets, and the platform test
.github/workflows/   checks run on every pull request
```

## Licence

[MIT](LICENSE)
