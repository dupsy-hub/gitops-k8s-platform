#!/usr/bin/env bash
# Writes one password to the vault. Asks for it without showing it, so it does
# not end up in the shell history.
#
# Usage: scripts/secret-set.sh PATH KEY      e.g. demo/app password
# For scripts, the value can be piped in instead.
set -euo pipefail

path=${1:?usage: secret-set.sh PATH KEY}
key=${2:?usage: secret-set.sh PATH KEY}

if [ -t 0 ]; then
  read -rsp "New value for $key in $path: " value
  echo
else
  value=$(cat)
fi
[ -n "$value" ] || { echo "The value is empty; nothing was changed." >&2; exit 1; }

# A login token that expires after 10 minutes.
jwt=$(kubectl create token secret-writer -n openbao --duration=10m)

# Both go in through stdin, so neither shows up in a process list.
# shellcheck disable=SC2016 # expanded inside the vault pod, not here
printf '%s\n%s' "$jwt" "$value" | kubectl exec -i -n openbao openbao-0 -- sh -c '
  read -r jwt
  BAO_TOKEN=$(printf %s "$jwt" | bao write -field=token auth/kubernetes/login role=secret-writer jwt=-)
  export BAO_TOKEN
  bao kv put -mount=secret "$1" "$2=-" >/dev/null
' sh "$path" "$key"
echo "Saved $key in $path."
