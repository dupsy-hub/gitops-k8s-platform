# gitops-k8s-platform

A small Kubernetes platform where Git is the only way to make a change.
Argo CD watches this repository and keeps the cluster matching it: merging a
pull request deploys, and reverting a commit rolls back.

It runs on a laptop with k3d (k3s in Docker), so it costs nothing.

> Status: in progress. Argo CD deploys a demo app from this repository.

## Roadmap

- [x] Local cluster defined in code
- [x] Argo CD, deploying a demo app from Git
- [ ] Argo CD managing itself and every other app from Git
- [ ] HTTPS certificates with cert-manager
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
make argocd-install   # install Argo CD
kubectl apply -f argocd/apps/demo.yaml   # let it deploy the demo app
make argocd-ui        # dashboard on http://localhost:8081
make cluster-stop     # free the memory, keep everything
make cluster-start    # carry on
make cluster-delete   # remove it completely
```

The cluster answers on `http://localhost:8080` and `https://localhost:8443`,
from this machine only. The demo app is on `http://demo.localhost:8080`.

## Repository layout

```text
cluster/             the local cluster (k3d)
argocd/              Argo CD settings, and the list of apps it manages
apps/                the Kubernetes files of each app
.github/workflows/   checks run on every pull request
```

## Licence

[MIT](LICENSE)
