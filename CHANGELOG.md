# Changelog

All notable changes to this project are recorded here. Versions follow
[semantic versioning](https://semver.org).

## [1.0.0] - 2026-12-20

First stable release.

### Platform

- Local k3d cluster defined in code.
- Argo CD manages itself and every other app from this repository. Merging a
  pull request deploys, and reverting it rolls back.
- HTTPS certificates from a private CA, with cert-manager.
- Passwords live in OpenBao and reach apps through External Secrets. The vault
  sets itself up and unlocks itself after a restart.
- Prometheus and a Grafana dashboard kept in Git, small enough for a laptop
  with 8 GB of memory. Grafana is off until it is needed.

### Releases

- New versions of the demo app go to 1 copy of 4 first. Argo Rollouts takes
  them back if 5% or more of their requests fail.

### Tests

- CI on every pull request: YAML, workflow and Kubernetes file checks, and
  secret scanning.
- Pull requests that change the platform build all of it on a temporary
  cluster, including a vault restart, a password change, and a bad and a good
  release.

### Known limits

- One node and one copy of most tools, so it is not highly available.
- The unlock key of the vault is a Kubernetes Secret in the same cluster.
- No alerts, no backups, and no long-term storage of metrics.

[1.0.0]: https://github.com/dupsy-hub/gitops-k8s-platform/releases/tag/v1.0.0
