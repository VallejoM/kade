#!/usr/bin/env bash
# Install Argo CD once and apply the root Application. Run by `just argocd-bootstrap`, which sets the revision and environment.
set -euo pipefail

: "${KADE_REVISION:?}" "${KADE_ENVIRONMENT:?}"

# Helm only on first install: afterwards Argo CD owns these resources.
if helm status argocd -n argocd >/dev/null 2>&1; then
  echo "Argo CD is already installed; it now manages itself from Git."
else
  just argocd-reinstall
fi
kubectl wait --for=condition=Established crd/applications.argoproj.io --timeout=60s
touch .env
get() { sed -n "s/^$1=//p" .env | tail -1; }
grafana_url=""
if [ -n "$(get GRAFANA_URL)" ] && [ -n "$(get GRAFANA_OPERATOR_TOKEN)" ]; then
  grafana_url=$(get GRAFANA_URL)
else
  echo "GRAFANA_URL or GRAFANA_OPERATOR_TOKEN is missing in .env: dashboards and alert rules are not synced to Grafana."
fi
helm template root platform/gitops/root \
  --set bootstrap=true --set environment="$KADE_ENVIRONMENT" --set-string revision="$KADE_REVISION" \
  --set-string grafanaUrl="$grafana_url" \
  --show-only templates/root.yaml | kubectl apply -f -
echo "Root Application applied at revision ${KADE_REVISION}. Watch it with: kubectl get applications -n argocd -w"
echo "UI: kubectl port-forward -n argocd svc/argocd-server 8080:443"
echo "Admin password: kubectl get secret -n argocd argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
