#!/usr/bin/env bash
# Create the Secrets for Grafana Cloud from .env: Alloy's export credentials and, if set, the grafana-operator token.
set -euo pipefail

touch .env
get() { sed -n "s/^$1=//p" .env | tail -1; }
url=$(get GRAFANA_CLOUD_OTLP_ENDPOINT); user=$(get GRAFANA_CLOUD_INSTANCE_ID); token=$(get GRAFANA_CLOUD_TOKEN)
if [ -z "$url" ] || [ -z "$user" ] || [ -z "$token" ]; then
  # Alloy does not start without the Secret, so CI and new clones get one that points nowhere.
  echo "GRAFANA_CLOUD_OTLP_ENDPOINT, GRAFANA_CLOUD_INSTANCE_ID or GRAFANA_CLOUD_TOKEN is missing in .env: Alloy runs but drops all telemetry."
  url="http://127.0.0.1:9"; user="none"; token="none"
fi
kubectl create namespace kade-observability --dry-run=client -o yaml | kubectl apply -f - >/dev/null
# Through files, not --from-literal, so the token is not in the process list.
kubectl create secret generic grafana-cloud -n kade-observability \
  --from-file=url=<(printf '%s' "$url") \
  --from-file=username=<(printf '%s' "$user") \
  --from-file=password=<(printf '%s' "$token") \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null
echo "Secret grafana-cloud in kade-observability is up to date."
operator_token=$(get GRAFANA_OPERATOR_TOKEN)
if [ -n "$operator_token" ]; then
  kubectl create secret generic grafana-operator -n kade-observability \
    --from-file=token=<(printf '%s' "$operator_token") \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  echo "Secret grafana-operator in kade-observability is up to date."
fi
