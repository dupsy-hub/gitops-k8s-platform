# gitops-k8s-platform

A small Kubernetes platform where Git is the only way to make a change.
Argo CD watches this repository and keeps the cluster matching it: merging a
pull request deploys, and reverting a commit rolls back.

It runs on a laptop with k3d (k3s in Docker), so it costs nothing.

> Status: in progress. Argo CD manages itself and a demo app from this
> repository.

## Roadmap

- [x] Local cluster defined in code
- [x] Argo CD, deploying a demo app from Git
- [x] Argo CD managing itself and every other app from Git
- [x] HTTPS certificates with cert-manager
- [ ] Secrets kept out of Git
- [ ] Metrics and dashboards with Prometheus and Grafana
- [ ] Gradual releases with automatic rollback (Argo Rollouts)

## Use it

Requirements: Docker, [k3d](https://k3d.io),
[kubectl](https://kubernetes.io/docs/tasks/tools/) and
[Helm](https://helm.sh/docs/intro/install/). About 4 GB of free
memory is recommended.

```bash
make cluster-up       # create the cluster
make argocd-install   # install Argo CD, which then deploys everything else
make argocd-ui        # dashboard on http://localhost:8081
make cluster-stop     # free the memory, keep everything
make cluster-start    # carry on
make cluster-delete   # remove it completely
```

The cluster answers on `http://localhost:8080` and `https://localhost:8443`,
from this machine only. The demo app is on `https://demo.localhost:8443`. Its
certificate is signed by a private CA inside the cluster, so browsers show a
warning.

## How it fits together

```text
argocd/root.yaml ──watches──► argocd/apps/
                                ├─ argocd.yaml                 Argo CD itself
                                ├─ cert-manager.yaml           HTTPS certificates
                                ├─ cert-manager-issuers.yaml   the private CA
                                └─ demo.yaml                   the demo app
```

To add a tool, add a file to `argocd/apps/` and merge it. To upgrade Argo CD,
change its version in `argocd/apps/argocd.yaml`. To roll back, revert the
commit.

## Repository layout

```text
cluster/             the local cluster (k3d)
argocd/              Argo CD settings, and the list of apps it manages
apps/                the Kubernetes files of each app
.github/workflows/   checks run on every pull request
```

## Licence

[MIT](LICENSE)
