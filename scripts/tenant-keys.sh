#!/usr/bin/env bash
# Give every deployed tenant a gateway key, kept in .env and generated on first use; remove keys of deleted tenants.
set -euo pipefail

touch .env
for t in $(kubectl get namespaces -l kade.vallejom.github.io/tenant -o jsonpath='{.items[*].metadata.name}'); do
  t="${t#tenant-}"
  var="KADE_TENANT_KEY_$(tr 'a-z-' 'A-Z_' <<<"$t")"
  key=$(sed -n "s/^${var}=//p" .env | tail -1)
  if [ -z "$key" ]; then
    key="kade-$(openssl rand -hex 32)"
    echo "${var}=${key}" >> .env
  fi
  # Through files, not --from-literal, so the key is not in the process list.
  kubectl create secret generic "tenant-${t}-key" -n kade-gateway \
    --from-file="${t}"=<(printf '{"key":"%s","metadata":{"tenant":"%s"}}' "$key" "$t") \
    --dry-run=client -o yaml | kubectl label --local -f - kade.vallejom.github.io/tenant="$t" -o yaml | kubectl apply -f - >/dev/null
  kubectl create secret generic gateway-key -n "tenant-${t}" \
    --from-file=api-key=<(printf '%s' "$key") \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  echo "tenant ${t}: key in .env as ${var}"
done
for s in $(kubectl get secrets -n kade-gateway -l kade.vallejom.github.io/tenant -o jsonpath='{.items[*].metadata.name}'); do
  t="${s#tenant-}"; t="${t%-key}"
  # An assignment, so that set -e stops on an API error instead of deleting a live tenant's key.
  ns=$(kubectl get namespace "tenant-${t}" --ignore-not-found -o name)
  if [ -z "$ns" ]; then
    kubectl delete secret "$s" -n kade-gateway
  fi
done
