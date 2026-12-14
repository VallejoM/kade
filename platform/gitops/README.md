# GitOps (Argo CD)

Everything inside the cluster is deployed by Argo CD from this directory ([ADR-0011](../../docs/adr/0011-delivery.md)).

- Milestone: M1 (local), M3 (cloud)
- Reuses: the [Argo CD Helm chart](https://github.com/argoproj/argo-helm) and the [app-of-apps pattern](https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/); upstream Helm charts for every component listed in [components.md](../../docs/components.md)
- Builds: the app-of-apps and per-environment values

## Layout

```text
gitops/
  bootstrap/
    argocd-values.yaml   Helm values for Argo CD, used by `just up` and by apps/argocd.yaml
    root-local.yaml      root Application for the local environment; the only file applied by hand
  apps/                  one Application per component; the root creates one child per file
    argocd.yaml          Argo CD manages itself
    gateway-api-crds.yaml  Gateway API (standard channel) and Inference Extension CRDs
  environments/          (planned) per-environment values: local/ for kind, cloud/ for EKS
```

## How it starts

1. `just up` creates the kind cluster.
2. `just argocd-bootstrap` installs Argo CD with Helm, **only if it is not installed yet**, then applies `bootstrap/root-local.yaml`.
3. The root Application syncs `apps/` from `main` and creates the child Applications.
4. The `argocd` child adopts the resources that Helm installed. From then on Argo CD upgrades itself from Git.

Helm runs only once because two owners for the same resources fight: a second `helm upgrade` would overwrite whatever Argo CD synced from Git.

## Decisions

| Setting | Where | Why |
| --- | --- | --- |
| No `resources-finalizer` | `root-local`, `argocd` | Deleting either Application must not delete the platform or Argo CD itself. Component Applications may use the finalizer. |
| `prune: true`, `selfHeal: true` | `root-local` | Removing a file from `apps/` removes its Application; manual edits are reverted. |
| `prune: false` | `argocd` | A bad render must not delete Argo CD's own resources. Prune by hand after reading the diff. |
| Multi-source with `ref: values` | `argocd` | The chart comes from the Helm repository and the values from this repository, without copying the chart. |
| `releaseName: argocd` | `argocd` | Matches the Helm release from `just up`, so Argo CD adopts the same resources instead of creating a second set. |
| `ServerSideApply=true` | `argocd`, `gateway-api-crds` | Large CRDs (Argo CD's ApplicationSet is about 1.5 MB, Gateway API's HTTPRoute about 470 KiB) exceed the 256 KiB limit of the annotation that client-side apply writes. |
| Health check for `argoproj.io/Application` | `argocd-values.yaml` | Argo CD does not assess the health of Application resources by default, so the root would not wait for one sync wave to be healthy before the next. Side effect: an unhealthy child holds back the children in later waves. |
| Gateway API standard channel, not experimental | `gateway-api-crds` | agentgateway needs nothing experimental for inference routing. The `safe-upgrades` admission policy that ships with Gateway API 1.7 rejects experimental CRDs over standard ones and downgrades below 1.7, so the channel is hard to change later. |
| Upstream repositories as sources, pinned by tag | `gateway-api-crds` | No copy of about 1.2 MB of upstream YAML in this repository. Renovate's `argocd` manager updates Git tags, not commit SHAs. |
| Separate Application, sync wave `-10` | `gateway-api-crds` | The CRDs are cluster-wide and shared by agentgateway, the endpoint picker and tenants; they must exist before any of them syncs and must not share a lifecycle with one of them. |
| `prune: false`, no finalizer | `gateway-api-crds` | Deleting a CRD deletes every resource of that kind in the cluster. CRDs are removed by hand only. |
| `global.nodeSelector: kade/pool=platform` | `argocd-values.yaml` | Argo CD is a platform component; see [platform/local](../local/README.md). |
| Dex and notifications off | `argocd-values.yaml` | No SSO in v1; alerts come from Grafana, not Argo CD. |
| ApplicationSet controller on | `argocd-values.yaml` | Tenants are rendered by an ApplicationSet, one per file in `tenants/`. |
| Images pinned by multi-arch index digest | `argocd-values.yaml` | The chart renders `repository:tag`, so `tag: "vX@sha256:…"` works. The index digest works on arm64 laptops and amd64 runners. |

## Working with it

| Task | How |
| --- | --- |
| Open the UI | `kubectl port-forward -n argocd svc/argocd-server 8080:443`, user `admin`, password from `kubectl get secret -n argocd argocd-initial-admin-secret -o jsonpath='{.data.password}' \| base64 -d` |
| Test a branch before merging | Set `targetRevision` to the branch in `root-local.yaml` and in the `values` source of `apps/argocd.yaml`, apply the root, and do not commit the change. |
| Upgrade Argo CD | Change the chart version in `apps/argocd.yaml` and `argocd_chart_version` in the justfile together. Renovate groups both. |
| Argo CD broke itself (for example a bad image tag) | `just argocd-reinstall` runs Helm directly and bypasses Git. With Helm 4 it passes `--force-conflicts`: Helm applies server-side, Argo CD's `argocd-controller` field manager already owns those fields, and in a repair Helm must take them. Fix the values in Git afterwards, or the next sync repeats the problem. |

## Known behaviour

- Without a webhook, Argo CD polls Git every 120 seconds plus up to 60 seconds of jitter (`timeout.reconciliation`). A change reaches kind in up to three minutes.
- If the repo server is down, nothing restarts it from Git: rendering needs the repo server, so self-heal cannot run. The controller logs `Ignoring temporary failed attempt to compare app state against repo` and keeps the last sync status, so applications still show `Synced`. Sync status is not a health signal for Argo CD itself; alert on the repo server's availability instead (milestone M1 telemetry).

## Rules

- Chart versions and image digests are pinned here and recorded in `docs/components.md`.
- Environment differences live only in `environments/`; the applications are shared.
- Tenants are not listed by hand: an ApplicationSet renders one tenant chart per file in `tenants/`.
