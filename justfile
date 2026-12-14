# Kade command runner. Run `just` to list commands.

set shell := ["bash", "-euo", "pipefail", "-c"]

# Local mode pins. The kind version lives in its own file so that CI reads the
# same value. Update the node image together with kind, from the kind release notes.
kind_version := trim(read("platform/local/kind-version"))
kind_node_image := "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
cluster := "kade"

# Keep in sync with platform/gitops/apps/argocd.yaml.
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
    mem_gib=$(( $(docker info --format '{{{{.MemTotal}}') / 1024 / 1024 / 1024 ))
    if [ "$mem_gib" -lt 8 ]; then
      echo "warning: Docker has ${mem_gib} GiB of memory; 8 GiB or more is recommended"
    fi
    echo "ok: docker (${mem_gib} GiB), kind $installed, kubectl $(kubectl version --client -o json | sed -n 's/.*"gitVersion": "\(v[^"]*\)".*/\1/p' | head -1)"

# Local mode: create the kind cluster, install Argo CD and sync the local environment
up: doctor
    #!/usr/bin/env bash
    set -euo pipefail
    if kind get clusters 2>/dev/null | grep -qx "{{ cluster }}"; then
      echo "Cluster {{ cluster }} already exists."
    else
      kind create cluster --config platform/local/kind-config.yaml --image "{{ kind_node_image }}" --wait 180s
    fi
    kubectl config use-context "kind-{{ cluster }}" >/dev/null
    kubectl wait --for=condition=Ready nodes --all --timeout=180s
    kubectl get nodes -L kade/pool
    just argocd-bootstrap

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
    kubectl apply -f platform/gitops/bootstrap/root-local.yaml
    echo "Root Application applied. Watch it with: kubectl get applications -n argocd -w"
    echo "UI: kubectl port-forward -n argocd svc/argocd-server 8080:443"
    echo "Admin password: kubectl get secret -n argocd argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"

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
