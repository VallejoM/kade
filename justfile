# Kade command runner. Run `just` to list commands.

set shell := ["bash", "-euo", "pipefail", "-c"]

# Local mode pins. The kind version lives in its own file so that CI reads the
# same value. Update the node image together with kind, from the kind release notes.
kind_version := trim(read("platform/local/kind-version"))
kind_node_image := "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
# KADE_CLUSTER runs a second local cluster next to the default one.
cluster := env("KADE_CLUSTER", "kade")
helm_version := trim(read("platform/local/helm-version"))
kubeconform_version := trim(read("platform/local/kubeconform-version"))
# Kubernetes version of kind_node_image, for schema validation.
kubernetes_version := replace_regex(kind_node_image, '^kindest/node:v([0-9.]+)@.*$', '$1')
# JSON schemas for CRDs (Gateway API, agentgateway, Argo CD), pinned to a commit of datreeio/CRDs-catalog.
crd_schemas := "https://raw.githubusercontent.com/datreeio/CRDs-catalog/c8d113b36f975e6aa942b34a80a2074d242dea08/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json"

# Git revision that Argo CD deploys: a branch, tag or commit SHA that exists on GitHub.
revision := env("KADE_REVISION", "main")
environment := "local"
root := "root-" + environment

# Keep in sync with platform/gitops/root/templates/apps/argocd.yaml.
argocd_chart_repo := "https://argoproj.github.io/argo-helm"
argocd_chart_version := "10.20.9"
argocd_values := "platform/gitops/bootstrap/argocd-values.yaml"

# List available commands
default:
    @just --list

# Install the pre-commit hooks
setup:
    pre-commit install

# Run every check that CI runs
lint:
    pre-commit run --all-files

# Validate tenant files against the schema
validate-tenants:
    pre-commit run check-jsonschema --all-files

# Lint the tenant chart and render it for every tenant file, validating the output against Kubernetes and CRD schemas
render-tenants:
    #!/usr/bin/env bash
    set -euo pipefail
    command -v kubeconform >/dev/null || { echo "missing: kubeconform {{ kubeconform_version }} (go install github.com/yannh/kubeconform/cmd/kubeconform@{{ kubeconform_version }})"; exit 1; }
    for f in tenants/*.yaml; do
      name=$(basename "$f" .yaml)
      if ! grep -qx "  name: ${name}" "$f"; then
        echo "$f: metadata.name must be '${name}', the file name"
        exit 1
      fi
      helm lint --strict --quiet platform/charts/tenant --values "$f" >&2
      helm template "tenant-${name}" platform/charts/tenant --values "$f"
      echo "---"
    done | kubeconform -strict -summary -kubernetes-version "{{ kubernetes_version }}" \
      -schema-location default -schema-location '{{ crd_schemas }}' -

# Render the root chart with every optional Application, validating them against Kubernetes and CRD schemas
render-root:
    #!/usr/bin/env bash
    set -euo pipefail
    command -v kubeconform >/dev/null || { echo "missing: kubeconform {{ kubeconform_version }} (go install github.com/yannh/kubeconform/cmd/kubeconform@{{ kubeconform_version }})"; exit 1; }
    helm lint --strict --quiet platform/gitops/root >&2
    helm template root platform/gitops/root --set bootstrap=true --set-string grafanaUrl=https://grafana.invalid \
      | kubeconform -strict -summary -kubernetes-version "{{ kubernetes_version }}" \
      -schema-location default -schema-location '{{ crd_schemas }}' -

# Render the Grafana resources, validating them against Kubernetes and CRD schemas
render-grafana:
    #!/usr/bin/env bash
    set -euo pipefail
    command -v kubeconform >/dev/null || { echo "missing: kubeconform {{ kubeconform_version }} (go install github.com/yannh/kubeconform/cmd/kubeconform@{{ kubeconform_version }})"; exit 1; }
    # CI has no Grafana, so `just up` never deploys these: this is their only check there.
    kubectl kustomize platform/gitops/components/grafana \
      | kubeconform -strict -summary -kubernetes-version "{{ kubernetes_version }}" \
      -schema-location default -schema-location '{{ crd_schemas }}' -

# Check the tools that local mode needs
doctor:
    #!/usr/bin/env bash
    set -euo pipefail
    fail=0
    for tool in docker kind kubectl helm; do
      if ! command -v "$tool" >/dev/null; then
        echo "missing: $tool (see platform/local/README.md)"
        fail=1
      fi
    done
    [ "$fail" -eq 0 ] || exit 1
    if ! docker info >/dev/null 2>&1; then
      echo "Docker is installed but not running. Start Docker Desktop, OrbStack or colima."
      exit 1
    fi
    installed=$(kind version | awk '{print $2}')
    if [ "$installed" != "{{ kind_version }}" ]; then
      echo "warning: kind $installed is installed, Kade is tested with {{ kind_version }}"
    fi
    helm_installed=$(helm version --template '{{{{ .Version }}')
    if [ "$helm_installed" != "{{ helm_version }}" ]; then
      echo "warning: helm $helm_installed is installed, Kade is tested with {{ helm_version }}"
    fi
    mem_gib=$(( $(docker info --format '{{{{.MemTotal}}') / 1024 / 1024 / 1024 ))
    if [ "$mem_gib" -lt 8 ]; then
      echo "warning: Docker has ${mem_gib} GiB of memory; 8 GiB or more is recommended"
    fi
    echo "ok: docker (${mem_gib} GiB), kind $installed, helm $helm_installed, kubectl $(kubectl version --client -o json | sed -n 's/.*"gitVersion": "\(v[^"]*\)".*/\1/p' | head -1)"

# Local mode: create the kind cluster, install Argo CD and wait until the local environment is synced
up: doctor
    #!/usr/bin/env bash
    set -euo pipefail
    if kind get clusters 2>/dev/null | grep -qx "{{ cluster }}"; then
      echo "Cluster {{ cluster }} already exists."
    else
      kind create cluster --name "{{ cluster }}" --config platform/local/kind-config.yaml --image "{{ kind_node_image }}" --wait 180s
    fi
    kubectl config use-context "kind-{{ cluster }}" >/dev/null
    kubectl wait --for=condition=Ready nodes --all --timeout=180s
    kubectl get nodes -L kade/pool
    just grafana-cloud-secret
    just argocd-bootstrap
    just argocd-wait
    just tenant-keys

# Install Argo CD once and apply the root Application. Safe to run again.
argocd-bootstrap:
    #!/usr/bin/env bash
    set -euo pipefail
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
      --set bootstrap=true --set environment={{ environment }} --set-string revision="{{ revision }}" \
      --set-string grafanaUrl="$grafana_url" \
      --show-only templates/root.yaml | kubectl apply -f -
    echo "Root Application applied at revision {{ revision }}. Watch it with: kubectl get applications -n argocd -w"
    echo "UI: kubectl port-forward -n argocd svc/argocd-server 8080:443"
    echo "Admin password: kubectl get secret -n argocd argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"

# Wait until every Application is Synced and Healthy, and the root is at the requested commit
argocd-wait timeout="600":
    #!/usr/bin/env bash
    set -euo pipefail
    deadline=$(( SECONDS + {{ timeout }} ))
    want=""
    if [[ "{{ revision }}" =~ ^[0-9a-f]{40}$ ]]; then want="{{ revision }}"; fi
    while true; do
      apps=$(kubectl get applications -n argocd -o jsonpath='{range .items[*]}{.metadata.name} {.status.sync.status} {.status.health.status}{"\n"}{end}')
      pending=$(awk 'NF && ($2 != "Synced" || $3 != "Healthy")' <<<"$apps")
      root=$(kubectl get application {{ root }} -n argocd -o jsonpath='{.status.sync.revision}' 2>/dev/null || true)
      if [ -n "$apps" ] && [ -z "$pending" ] && { [ -z "$want" ] || [ "$root" = "$want" ]; }; then
        echo "$apps"
        echo "{{ root }} is at ${root}"
        exit 0
      fi
      if [ "$SECONDS" -ge "$deadline" ]; then
        echo "Timed out after {{ timeout }}s. {{ root }} is at '${root}', expected '${want:-any}'. Not Synced and Healthy:"
        echo "${pending:-none}"
        kubectl get applications -n argocd -o jsonpath='{range .items[*]}{.metadata.name}: {.status.conditions}{"\n"}{end}'
        exit 1
      fi
      sleep 10
    done

# Create the Secrets for Grafana Cloud from .env: Alloy's export credentials and, if set, the grafana-operator token
grafana-cloud-secret:
    #!/usr/bin/env bash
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

# Give every deployed tenant a gateway key, kept in .env and generated on first use; remove keys of deleted tenants
tenant-keys:
    #!/usr/bin/env bash
    set -euo pipefail
    touch .env
    for t in $(kubectl get namespaces -l kade/tenant -o jsonpath='{.items[*].metadata.name}'); do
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
        --dry-run=client -o yaml | kubectl label --local -f - kade/tenant="$t" -o yaml | kubectl apply -f - >/dev/null
      kubectl create secret generic gateway-key -n "tenant-${t}" \
        --from-file=api-key=<(printf '%s' "$key") \
        --dry-run=client -o yaml | kubectl apply -f - >/dev/null
      echo "tenant ${t}: key in .env as ${var}"
    done
    for s in $(kubectl get secrets -n kade-gateway -l kade/tenant -o jsonpath='{.items[*].metadata.name}'); do
      t="${s#tenant-}"; t="${t%-key}"
      # An assignment, so that set -e stops on an API error instead of deleting a live tenant's key.
      ns=$(kubectl get namespace "tenant-${t}" --ignore-not-found -o name)
      if [ -z "$ns" ]; then
        kubectl delete secret "$s" -n kade-gateway
      fi
    done

# Send requests through the gateway as each tenant and check auth, allowlist, routing, streaming, the token limit and tenant attribution
smoke:
    tests/smoke/gateway.sh

# Install or repair Argo CD with Helm, bypassing Git. Use when Argo CD cannot fix itself.
argocd-reinstall:
    #!/usr/bin/env bash
    set -euo pipefail
    force=""
    # Helm 4 applies server-side and conflicts with the fields Argo CD manages; here Helm must win.
    if helm version --template '{{{{ .Version }}' | grep -q '^v4'; then
      force="--force-conflicts"
    fi
    helm upgrade --install argocd argo-cd \
      --repo "{{ argocd_chart_repo }}" --version "{{ argocd_chart_version }}" \
      --namespace argocd --create-namespace \
      --values "{{ argocd_values }}" \
      $force \
      --wait --timeout 5m

# Local mode: delete the kind cluster
down:
    kind delete cluster --name "{{ cluster }}"

# Cloud mode: create EKS with a spot GPU and deploy the platform (milestone M3)
cloud-up:
    @echo "Not implemented yet: milestone M3. See the GitHub milestones." && exit 1

# Cloud mode: destroy everything (milestone M3)
cloud-down:
    @echo "Not implemented yet: milestone M3. See the GitHub milestones." && exit 1

# Run a chaos scenario end to end: label, inject, investigate, score (milestone M4)
chaos scenario:
    @echo "Not implemented yet: milestone M4 ({{ scenario }}). See the GitHub milestones." && exit 1

# Run the eval suite and regenerate the report (milestone M5)
eval:
    @echo "Not implemented yet: milestone M5. See the GitHub milestones." && exit 1
