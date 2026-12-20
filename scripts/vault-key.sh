#!/usr/bin/env bash
# Creates the key the vault uses to unlock itself, straight into the cluster.
# It is never written to disk or to Git. Safe to run again: an existing key is
# kept, because the vault's data cannot be read without it.
set -euo pipefail

kubectl create namespace openbao --dry-run=client -o yaml | kubectl apply -f - >/dev/null

if kubectl get secret openbao-unseal -n openbao >/dev/null 2>&1; then
  echo "The vault key already exists; keeping it."
  exit 0
fi

openssl rand 32 | kubectl create secret generic openbao-unseal -n openbao --from-file=unseal.key=/dev/stdin
