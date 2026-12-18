#!/usr/bin/env bash
# Wait until every Application is Synced and Healthy, and the root is at the requested commit.
# Run by `just argocd-wait`, which sets the revision and the root's name. Usage: argocd-wait.sh <timeout seconds>
set -euo pipefail

: "${KADE_REVISION:?}" "${KADE_ROOT:?}"
timeout="${1:?timeout in seconds}"

deadline=$(( SECONDS + timeout ))
want=""
if [[ "$KADE_REVISION" =~ ^[0-9a-f]{40}$ ]]; then want="$KADE_REVISION"; fi
while true; do
  apps=$(kubectl get applications -n argocd -o jsonpath='{range .items[*]}{.metadata.name} {.status.sync.status} {.status.health.status}{"\n"}{end}')
  pending=$(awk 'NF && ($2 != "Synced" || $3 != "Healthy")' <<<"$apps")
  root=$(kubectl get application "$KADE_ROOT" -n argocd -o jsonpath='{.status.sync.revision}' 2>/dev/null || true)
  if [ -n "$apps" ] && [ -z "$pending" ] && { [ -z "$want" ] || [ "$root" = "$want" ]; }; then
    echo "$apps"
    echo "${KADE_ROOT} is at ${root}"
    exit 0
  fi
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "Timed out after ${timeout}s. ${KADE_ROOT} is at '${root}', expected '${want:-any}'. Not Synced and Healthy:"
    echo "${pending:-none}"
    kubectl get applications -n argocd -o jsonpath='{range .items[*]}{.metadata.name}: {.status.conditions}{"\n"}{end}'
    exit 1
  fi
  sleep 10
done
