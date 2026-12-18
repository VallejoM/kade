# Local mode

Runs Kade on a laptop with [kind](https://kind.sigs.k8s.io). No GPU is needed: model servers are [`llm-d-inference-sim`](https://github.com/llm-d/llm-d-inference-sim) replicas, and real answers come from an external API through the gateway. Local mode is the daily development loop and the CI target.

- Milestone: M1
- Reuses: kind, Argo CD, the agentgateway inference quickstart
- Builds: `kind-config.yaml`, the bootstrap behind `just up` and `just down`

## Status

| Step | State |
| --- | --- |
| kind cluster, `just up`, `just down`, `just doctor` | Done |
| Argo CD bootstrap and the `local` environment | Done |
| Gateway, simulators, tenants | Done |
| Telemetry to Grafana Cloud through Alloy | Done |

## Requirements

| Tool | Version | Notes |
| --- | --- | --- |
| Docker | Any recent | Docker Desktop, OrbStack or colima. Give it 8 GiB of memory or more. |
| kind | `v0.33.0` | Pinned in [`kind-version`](kind-version). Other versions may work; `just doctor` warns. |
| kubectl | Within one minor version of Kubernetes 1.37 | |
| just | 1.59 or later | Runs the commands. |
| helm | `v4.3.3` | Pinned in [`helm-version`](helm-version). Installs Argo CD the first time and renders the root Application. Helm 3 may work; `just doctor` warns. |

On macOS with Homebrew: `brew install kind kubectl just helm`.

Measured so far: the empty cluster is ready in about one minute on a GitHub runner (2 vCPU, 7 GiB). Requirements for the full platform are added here once it runs. The CI job writes the start time to its run summary.

## Commands

```bash
just doctor   # check tools, Docker and its memory
just up       # create the cluster, install Argo CD, apply the root, wait until everything is Synced and Healthy (safe to run again)
just down     # delete the cluster
```

Telemetry goes to Grafana Cloud when `.env` has `GRAFANA_CLOUD_OTLP_ENDPOINT`, `GRAFANA_CLOUD_INSTANCE_ID` and `GRAFANA_CLOUD_TOKEN`, from the OpenTelemetry tile of a Grafana Cloud stack (a token with write access to metrics and traces). `just up` turns them into a Secret; without them Alloy runs and drops everything. After changing them, run `just grafana-cloud-secret`.

`just up` creates a cluster named `kade`, switches `kubectl` to the context `kind-kade`, installs Argo CD, applies the root Application and waits up to 10 minutes for every Application to be Synced and Healthy. `KADE_REVISION=<branch, tag or SHA> just up` deploys that revision instead of `main`; it must be pushed to GitHub. `KADE_CLUSTER=<name>` runs a second cluster next to the first, but its telemetry still carries `cluster="kade-local"` (set in Git, in `components/observability/values.yaml`): with the same Grafana Cloud credentials, the two clusters' series mix in the dashboards and alerts. See [platform/gitops](../gitops/README.md) for what happens next.

## The cluster

| Node | Label | Runs |
| --- | --- | --- |
| `kade-control-plane` | none | Kubernetes API server, etcd, scheduler |
| `kade-worker` | `kade.vallejom.github.io/pool=platform` | Gateway, endpoint picker, simulators, Argo CD, Alloy |
| `kade-worker2` | `kade.vallejom.github.io/pool=tenants` | Tenant workloads |

The labels mirror the node pools in cloud mode, so the same `nodeSelector` works in both. They are labels, not taints: nothing stops a pod from landing on the wrong pool yet. Charts set `nodeSelector` when they are added.

## Pins

- kind version: [`kind-version`](kind-version), read by the justfile and by the CI job.
- Helm version: [`helm-version`](helm-version), read by the justfile and by the CI job. Helm 3 and 4 differ in how they apply (see `argocd-reinstall`), so CI must run the version that laptops run.
- Node image: `kind_node_image` in the [justfile](../../justfile), by digest. It is the default image of the pinned kind release.

Update both together. Take the image from the kind release notes for the new version.

## Done when

- `just up` creates the cluster, bootstraps Argo CD and syncs the `local` environment in under 15 minutes on a clean machine.
- `just down` removes everything.
- The CI smoke test runs the same steps in GitHub Actions.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| `Docker is installed but not running` | Start Docker Desktop, OrbStack or colima, then run `just up` again. |
| Pods fail with `too many open files` (Linux) | Raise inotify limits: `sudo sysctl fs.inotify.max_user_watches=524288 fs.inotify.max_user_instances=512`. |
| `just up` hangs at `Waiting for control-plane` | Docker has too little memory or CPU. Raise the limits and run `just down && just up`. |
