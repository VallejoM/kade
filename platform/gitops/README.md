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
    values.yaml          environment, repoURL, revision, grafanaUrl, bootstrap
    templates/root.yaml  the root Application; rendered only by `just argocd-bootstrap`
    templates/apps/      one Application per component
      argocd.yaml          Argo CD manages itself
      gateway-api-crds.yaml  Gateway API (standard channel) and Inference Extension CRDs
      agentgateway-crds.yaml agentgateway's own CRDs (AgentgatewayParameters, AgentgatewayPolicy, ...)
      agentgateway.yaml      agentgateway control plane, values in components/agentgateway/
      gateway.yaml           the Gateway that tenants and models attach to, from components/gateway/
      inference-sim.yaml     two simulated model servers, the kade-default AI backend and the ReferenceGrant for tenant routes, from components/inference-sim/
      inference-router.yaml  InferencePool and llm-d endpoint picker for kade-default, values in components/inference-router/
      observability.yaml     Alloy through the k8s-monitoring chart, exporting to Grafana Cloud, values in components/observability/
      grafana-operator.yaml  grafana-operator, values in components/grafana-operator/
      grafana.yaml           dashboards and alert rules for Grafana Cloud, from components/grafana/; only with grafanaUrl set
      tenants.yaml           ApplicationSet: one tenant chart (platform/charts/tenant) per file in tenants/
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
| Root as a Helm chart with `repoURL`, `revision` and `environment` values | `root/` | One value sets the Git revision of every child, so CI deploys the pull request and a branch is tested without edits. Children must use `{{ .Values.repoURL }}` and `{{ .Values.revision }}`, never the URL or `main` written out; a fork changes `repoURL` in `root/values.yaml` only. See [ADR-0012](../../docs/adr/0012-parametrised-root.md). |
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
| Sync waves `-10` CRDs, `-5` controller, `-3` Gateway, `0` workloads, `1` tenants | `apps/` | The root waits for each wave to be Healthy. Gateway health is its `Programmed` condition (built into Argo CD), so the `gateway` Application turns Healthy only when the controller has deployed a working proxy. |
| agentgateway charts and images from `ghcr.io/agentgateway` | `agentgateway*.yaml`, `components/agentgateway/values.yaml` | The release workflow pushes there, and digests can be read with anonymous pulls. The docs use `cr.agentgateway.dev`. Both images are pinned by index digest. The proxy image goes through `proxy.image.tag`, which the controller uses for every Gateway it deploys. |
| Control plane and Gateway in `kade-gateway` | `agentgateway`, `gateway` | The namespace layout in [architecture.md](../../docs/architecture.md#cluster-layout). Separate Applications because the controller is a platform add-on and the Gateway is Kade configuration. |
| `AgentgatewayParameters` with a `ClusterIP` Service | `components/gateway/` | kind has no load balancer, so a `LoadBalancer` Service never gets an address and the Gateway never becomes `Programmed`. `addresses[].routability: Cluster` would be the standard way, but it is experimental in Gateway API 1.7. |
| `allowedRoutes: Same` | `components/gateway/gateway.yaml` | Only routes in `kade-gateway` attach. The tenant chart renders each tenant's route and policy there, so a tenant cannot change its own limits ([ADR-0015](../../docs/adr/0015-tenant-routes-in-platform-namespace.md)). |
| Tracing policy to `otlp.kade-observability` | `components/gateway/tracing.yaml` | The gateway samples every request and exports OTLP gRPC to Alloy. Metrics need nothing: the proxy serves Prometheus on `:15020/metrics` with `prometheus.io/*` annotations, and Alloy scrapes by annotation. |
| `inferenceExtension.enabled: true` | `components/agentgateway/values.yaml` | The controller watches `InferencePool` and calls the endpoint picker for every request to a pool. |
| Chart `llm-d-router-gateway`, not `llm-d-router-standalone` | `inference-router` | Gateway mode: agentgateway is the proxy and asks the endpoint picker over ext_proc. Standalone mode adds an Envoy sidecar, a second proxy Kade does not need. |
| Pool and picker in their own Application | `inference-router` | The picker is upstream software with its own version; the simulators become vLLM in M3 and the pool stays. |
| Chart default `httpRoute.create: false`, routes per tenant only | `inference-router`, tenant chart | The chart's route matches `/` without authentication. Every route to the pool belongs to a tenant and requires its key; there is no open `/v1`. `components/inference-sim/referencegrant.yaml` lets routes in `kade-gateway` reference the pool and the AI backend. |
| `AgentgatewayBackend` `kade-default` (`ai.provider.custom`, pool as `backendRef`, no `model`) | `components/inference-sim/ai-backend.yaml` | Only an AI backend makes the gateway read token usage, so token rate limits and `gen_ai.*` telemetry need it. A `model` field would replace the model the client asked for. `backendRef` is namespace-local, so the backend lives in `kade-inference`. |
| `failureMode: FailOpen` | `components/inference-router/values.yaml` | If the picker is down, the gateway still sends requests to a ready pod. Routing gets worse, the service stays up. The `platform-epp-down` scenario measures it. |
| Chart's default scheduler profile | `components/inference-router/values.yaml` | Queue (weight 2), KV-cache utilisation (2) and prefix-cache (3) scorers. Upstream recommends `optimized-baseline` (prefix affinity and token load), whose affinity threshold is calibrated for an H100; revisit with vLLM in M3. Trap: a burst of short, similar prompts all goes to one pod. The burst arrives before the scraped queue metrics change, so only the prefix-cache score differs and it favours the pod that took the first request. Test the spread with distinct, long prompts in waves. |
| Endpoint picker log level `v: 4` | `components/inference-router/values.yaml` | Level 3 logs the chosen endpoint per request (`Request handled`); level 4 adds every candidate's score. Too verbose for production, right for learning. |
| Metrics without auth, `prometheus.io/*` annotations | `components/inference-router/values.yaml` | Alloy scrapes by annotation without a token. With auth on, the chart also creates a ClusterRole for TokenReview. |
| Simulator: `--max-num-seqs 4`, 200 ms to first token, 20 ms per token | `components/inference-sim/deployment.yaml` | A few parallel requests fill a replica, so `vllm:num_requests_waiting` rises and the picker has a difference to score. With zero latency every replica looks idle. |
| No Service for the simulators | `components/inference-sim/` | The InferencePool selects the pods by label; the gateway does not use a Service. |
| `global.nodeSelector: kade.vallejom.github.io/pool=platform` | `argocd-values.yaml` | Argo CD is a platform component; see [platform/local](../local/README.md). |
| Dex and notifications off | `argocd-values.yaml` | No SSO in v1; alerts come from Grafana, not Argo CD. |
| ApplicationSet controller on | `argocd-values.yaml` | Tenants are rendered by an ApplicationSet, one per file in `tenants/`. |
| Git files generator with Go templates, tenant file as a values file | `apps/tenants.yaml` | The generator reads `metadata.name` from each file; the chart gets the whole file through the `$values` source. `missingkey=error` fails the ApplicationSet on a file without `metadata.name` instead of creating `tenant-`. |
| Chart `k8s-monitoring` v4, one collector named `alloy` | `observability`, `components/observability/values.yaml` | The chart deploys the alloy-operator, and the operator installs each `Alloy` resource as a Helm release of the Alloy chart. One collector runs the OTLP receiver, annotation scraping and cluster metrics in local mode; split them in cloud mode if one pod is not enough. |
| Order of CRD and `Alloy` resource | `observability` | The Alloy CRD is in the `crds/` folder of a subchart, which Argo CD applies before the other resources of the same sync. The operator's Deployment and the `Alloy` resource then sync together; the operator retries until it is up. No sync wave is needed. |
| `alloy-operator.waitForAlloyRemoval.enabled: false` | `components/observability/values.yaml` | The chart's post-install hook puts a finalizer on the operator Deployment, and its `pre-delete` hook should remove the `Alloy` resources and then that finalizer. Argo CD documents Helm `pre-delete` as `PreDelete`, but in a test with Argo CD 3.6.6 the hook did not run and deleting the Application hung on the finalizer. Without the hooks, deleting the Application took under 10 seconds and left no `observability-alloy` release or ClusterRole behind. Retry the hooks when upgrading Argo CD or the chart. |
| Autodiscovery reads `prometheus.io/*` | `components/observability/values.yaml` | The chart's default is `k8s.grafana.com/scrape`; the gateway, endpoint picker and simulator charts set `prometheus.io/*`. With the default, Alloy found no targets and no gateway metric reached Grafana Cloud. |
| Service `otlp` (`extraService.fullname`) | `components/observability/values.yaml` | The address the gateway and the endpoint picker already export to: `otlp.kade-observability:4317` (gRPC) and `:4318` (HTTP). |
| Destination `grafanaCloud`: OTLP over HTTP, traces and metrics, no logs | `components/observability/values.yaml` | One endpoint for every signal. URL, instance ID and token come from the `grafana-cloud` Secret that `just grafana-cloud-secret` creates from `.env`; only the Secret's name is in Git. Logs stay off to keep within the free tier. |
| Alloy image by `tag` and `digest` in two fields | `components/observability/values.yaml` | The Alloy chart copies `image.tag` into a label, where `@sha256:` is not allowed. The other images take `tag: "vX@sha256:…"`. A second pattern in `renovate.json` updates the split form. |
| Health check for `collectors.grafana.com/Alloy` | `argocd-values.yaml` | Without it Argo CD shows the `Alloy` resource Healthy even when the operator fails to install it. The check reads the operator's `ReleaseFailed` and `Deployed` conditions. |
| Health checks for `AgentgatewayPolicy` and `AgentgatewayBackend` | `argocd-values.yaml` | Without them a policy or backend that the controller rejects shows Healthy and `just argocd-wait` passes. A policy is Degraded on any `False` condition except `Pending` (for example `Accepted` `Invalid` or `Attached` `Overridden`), Progressing while `Pending`, and Healthy otherwise. `PartiallyValid` stays Healthy, with the reason in the message: a tenant policy is `PartiallyValid` until `just tenant-keys` creates its key. A backend follows its `Accepted` condition. Checked with `argocd admin settings resource-overrides health` against statuses copied from the agentgateway v1.8.1 controller, not yet by breaking a resource in kind. |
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
