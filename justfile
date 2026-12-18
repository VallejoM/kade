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
    @KADE_KIND_VERSION="{{ kind_version }}" KADE_HELM_VERSION="{{ helm_version }}" scripts/doctor.sh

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
    kubectl get nodes -L kade.vallejom.github.io/pool
    just grafana-cloud-secret
    just argocd-bootstrap
    just argocd-wait
    just tenant-keys

# Install Argo CD once and apply the root Application. Safe to run again.
argocd-bootstrap:
    @KADE_REVISION="{{ revision }}" KADE_ENVIRONMENT="{{ environment }}" scripts/argocd-bootstrap.sh

# Wait until every Application is Synced and Healthy, and the root is at the requested commit
argocd-wait timeout="600":
    @KADE_REVISION="{{ revision }}" KADE_ROOT="{{ root }}" scripts/argocd-wait.sh "{{ timeout }}"

# Create the Secrets for Grafana Cloud from .env: Alloy's export credentials and, if set, the grafana-operator token
grafana-cloud-secret:
    @scripts/grafana-cloud-secret.sh

# Give every deployed tenant a gateway key, kept in .env and generated on first use; remove keys of deleted tenants
tenant-keys:
    @scripts/tenant-keys.sh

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
