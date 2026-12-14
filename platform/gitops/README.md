# GitOps (Argo CD)

Everything inside the cluster is deployed by Argo CD from this directory ([ADR-0011](../../docs/adr/0011-delivery.md)).

- Milestone: M1 (local), M3 (cloud)
- Reuses: the [Argo CD Helm chart](https://github.com/argoproj/argo-helm) and the [app-of-apps pattern](https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/); upstream Helm charts for every component listed in [components.md](../../docs/components.md)
- Builds: the app-of-apps and per-environment values

## Layout

```text
gitops/
  bootstrap/
    argocd-values.yaml   Helm values for Argo CD, used by `just up` and by the argocd Application
  root/                  Helm chart for the app-of-apps (ADR-0012)
    values.yaml          environment, revision, bootstrap
    templates/root.yaml  the root Application; rendered only by `just argocd-bootstrap`
    templates/apps/      one Application per component
      argocd.yaml          Argo CD manages itself
      gateway-api-crds.yaml  Gateway API (standard channel) and Inference Extension CRDs
      agentgateway-crds.yaml agentgateway's own CRDs (AgentgatewayParameters, AgentgatewayPolicy, ...)
      agentgateway.yaml      agentgateway control plane, values in components/agentgateway/
      gateway.yaml           the Gateway that tenants and models attach to, from components/gateway/
      inference-sim.yaml     one simulated model server behind the Gateway, from components/inference-sim/
  components/            Helm values and plain manifests that the Applications above read
  environments/          (planned) per-environment values: local/ for kind, cloud/ for EKS
```

## How it starts

1. `just up` creates the kind cluster.
2. `just argocd-bootstrap` installs Argo CD with Helm, **only if it is not installed yet**, then renders `root/templates/root.yaml` with the revision in `KADE_REVISION` (default `main`) and applies it as `root-local`.
3. The root Application renders the `root/` chart at that revision and creates the child Applications. Every child that reads this repository uses the same revision.
4. The `argocd` child adopts the resources that Helm installed. From then on Argo CD upgrades itself from Git.
5. `just argocd-wait` returns once every Application is Synced and Healthy. If the revision is a commit SHA, it also checks that the root synced that commit.

Helm runs only once because two owners for the same resources fight: a second `helm upgrade` would overwrite whatever Argo CD synced from Git.

## Decisions

| Setting | Where | Why |
| --- | --- | --- |
| No `resources-finalizer` | `root-local`, `argocd` | Deleting either Application must not delete the platform or Argo CD itself. Component Applications may use the finalizer. |
| `prune: true`, `selfHeal: true` | `root-local` | Removing a file from `root/templates/apps/` removes its Application; manual edits are reverted. |
| Root as a Helm chart with `revision` and `environment` values | `root/` | One value sets the Git revision of every child, so CI deploys the pull request and a branch is tested without edits. Children must use `{{ .Values.revision }}`, never `main`. See [ADR-0012](../../docs/adr/0012-parametrised-root.md). |
| `bootstrap: false` by default | `root/templates/root.yaml` | Argo CD renders the chart without the root, so the root does not manage itself. Only `just argocd-bootstrap` renders it. The file is not valid YAML and the YAML linters skip it. |
| `prune: false` | `argocd` | A bad render must not delete Argo CD's own resources. Prune by hand after reading the diff. |
| Multi-source with `ref: values` | `argocd` | The chart comes from the Helm repository and the values from this repository, without copying the chart. |
| `releaseName: argocd` | `argocd` | Matches the Helm release from `just up`, so Argo CD adopts the same resources instead of creating a second set. |
| `ServerSideApply=true` | `argocd`, `gateway-api-crds` | Large CRDs (Argo CD's ApplicationSet is about 1.5 MB, Gateway API's HTTPRoute about 470 KiB) exceed the 256 KiB limit of the annotation that client-side apply writes. |
| Health check for `argoproj.io/Application` | `argocd-values.yaml` | Argo CD does not assess the health of Application resources by default, so the root would not wait for one sync wave to be healthy before the next. Side effect: an unhealthy child holds back the children in later waves. |
| Gateway API standard channel, not experimental | `gateway-api-crds` | agentgateway needs nothing experimental for inference routing. The `safe-upgrades` admission policy that ships with Gateway API 1.7 rejects experimental CRDs over standard ones and downgrades below 1.7, so the channel is hard to change later. |
| Upstream repositories as sources, pinned by tag | `gateway-api-crds` | No copy of about 1.2 MB of upstream YAML in this repository. Renovate's `argocd` manager updates Git tags, not commit SHAs. |
| Separate Application, sync wave `-10` | `gateway-api-crds` | The CRDs are cluster-wide and shared by agentgateway, the endpoint picker and tenants; they must exist before any of them syncs and must not share a lifecycle with one of them. |
| `prune: false`, no finalizer | `gateway-api-crds` | Deleting a CRD deletes every resource of that kind in the cluster. CRDs are removed by hand only. |
| Sync waves `-10` CRDs, `-5` controller, `-3` Gateway, `0` workloads | `apps/` | The root waits for each wave to be Healthy. Gateway health is its `Programmed` condition (built into Argo CD), so the `gateway` Application turns Healthy only when the controller has deployed a working proxy. |
| agentgateway charts and images from `ghcr.io/agentgateway` | `agentgateway*.yaml`, `components/agentgateway/values.yaml` | The release workflow pushes there, and digests can be read with anonymous pulls. The docs use `cr.agentgateway.dev`. Both images are pinned by index digest. The proxy image goes through `proxy.image.tag`, which the controller uses for every Gateway it deploys. |
| Control plane and Gateway in `kade-gateway` | `agentgateway`, `gateway` | The namespace layout in [architecture.md](../../docs/architecture.md#cluster-layout). Separate Applications because the controller is a platform add-on and the Gateway is Kade configuration. |
| `AgentgatewayParameters` with a `ClusterIP` Service | `components/gateway/` | kind has no load balancer, so a `LoadBalancer` Service never gets an address and the Gateway never becomes `Programmed`. `addresses[].routability: Cluster` would be the standard way, but it is experimental in Gateway API 1.7. |
| `allowedRoutes` limited to listed namespaces | `components/gateway/gateway.yaml` | Only namespaces on the list can attach routes; tenants are added by the tenant chart (#11). |
| Tracing policy to `otlp.kade-observability` | `components/gateway/tracing.yaml` | The gateway samples every request and exports OTLP gRPC. Alloy (#14) must serve that address; until then spans are dropped. Metrics need nothing: the proxy serves Prometheus on `:15020/metrics` with `prometheus.io/*` annotations. |
| `inferenceExtension.enabled: true` | `components/agentgateway/values.yaml` | The controller watches `InferencePool` and calls the endpoint picker. Issue #9 adds the pool. |
| `global.nodeSelector: kade/pool=platform` | `argocd-values.yaml` | Argo CD is a platform component; see [platform/local](../local/README.md). |
| Dex and notifications off | `argocd-values.yaml` | No SSO in v1; alerts come from Grafana, not Argo CD. |
| ApplicationSet controller on | `argocd-values.yaml` | Tenants are rendered by an ApplicationSet, one per file in `tenants/`. |
| Images pinned by multi-arch index digest | `argocd-values.yaml` | The chart renders `repository:tag`, so `tag: "vX@sha256:…"` works. The index digest works on arm64 laptops and amd64 runners. |

## Working with it

| Task | How |
| --- | --- |
| Open the UI | `kubectl port-forward -n argocd svc/argocd-server 8080:443`, user `admin`, password from `kubectl get secret -n argocd argocd-initial-admin-secret -o jsonpath='{.data.password}' \| base64 -d` |
| Test a branch before merging | Push it, then `KADE_REVISION=<branch> just argocd-bootstrap` on a running cluster, or `KADE_REVISION=<branch> just up`. Run `just argocd-bootstrap` without it to go back to `main`. |
| Upgrade Argo CD | Change the chart version in `root/templates/apps/argocd.yaml` and `argocd_chart_version` in the justfile together. Renovate groups both. |
| Argo CD broke itself (for example a bad image tag) | `just argocd-reinstall` runs Helm directly and bypasses Git. With Helm 4 it passes `--force-conflicts`: Helm applies server-side, Argo CD's `argocd-controller` field manager already owns those fields, and in a repair Helm must take them. Fix the values in Git afterwards, or the next sync repeats the problem. |

## Known behaviour

- Without a webhook, Argo CD polls Git every 120 seconds plus up to 60 seconds of jitter (`timeout.reconciliation`). A change reaches kind in up to three minutes.
- If the repo server is down, nothing restarts it from Git: rendering needs the repo server, so self-heal cannot run. The controller logs `Ignoring temporary failed attempt to compare app state against repo` and keeps the last sync status, so applications still show `Synced`. Sync status is not a health signal for Argo CD itself; alert on the repo server's availability instead (milestone M1 telemetry).

## Rules

- Chart versions and image digests are pinned here and recorded in `docs/components.md`.
- Environment differences live only in `environments/`; the applications are shared.
- Tenants are not listed by hand: an ApplicationSet renders one tenant chart per file in `tenants/`.
