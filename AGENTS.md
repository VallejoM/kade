# Instructions for coding agents

This file tells AI coding agents (Cursor, Claude Code, Codex and others) how to work in this repository. It is the single source of the technical rules; [CONTRIBUTING.md](CONTRIBUTING.md) covers the human process (issues, releases, DCO) and links here.

## What Kade is

A self-hosted, multi-tenant AI platform on Kubernetes with an SRE agent evaluated against injected, labelled incidents. Start with [README.md](README.md), [docs/architecture.md](docs/architecture.md) and the open [milestone](https://github.com/VallejoM/kade/milestones) with its issues.

## Where things live

Folders marked *planned* hold only a README until their milestone.

| Path | Contents |
| --- | --- |
| `docs/` | Vision, architecture, ADRs, evaluation, observability, security, prior art |
| `platform/local/` | kind configuration for local mode |
| `platform/gitops/` | Argo CD bootstrap (`bootstrap/`), the app-of-apps chart (`root/`, one Application per component in `root/templates/apps/`) and the values and manifests those Applications read (`components/`) |
| `tenants/` | Tenant files, validated against `tenants/schema/tenant.schema.json` |
| `evals/` | Incident label schema and examples |
| `chaos/` | Incident scenarios with their expected root cause, validated against `chaos/schema/scenario.schema.json` |
| `tests/schemas/` | Invalid fixtures that each schema must reject |
| `scripts/` | Shell scripts behind the longer `just` recipes, checked by ShellCheck |
| `tests/smoke/` | Requests through the gateway that CI sends after `just up` |
| `platform/charts/tenant/` | Chart that renders a tenant file into platform resources, one Argo CD Application per tenant |
| `platform/infra/terraform/` | *Planned, M3:* cloud infrastructure (EKS, Karpenter, IAM, S3) |
| `workloads/` | *Planned, M2 to M5:* shop values, `triage-agent`, `knowledge-mcp`, load profiles |
| `dashboards/` | Grafana dashboards as JSON, delivered to Grafana Cloud by the grafana-operator with the alert rules in `platform/gitops/components/grafana/` |
| `knowledge/` | *Planned:* runbooks and postmortems |

## Commands

```bash
just            # list all commands
just setup      # install pre-commit hooks
just lint       # run every check CI runs
just doctor     # check the tools local mode needs
just up         # create the kind cluster, install Argo CD, sync and wait until everything is Synced and Healthy
                # KADE_REVISION=<branch or SHA> just up deploys that revision instead of main
                # KADE_CLUSTER=<name> runs a second cluster next to the default one
just down       # delete it
just tenant-keys      # create or rotate tenant gateway keys from .env (part of just up)
just grafana-cloud-secret   # create the Secrets for Grafana Cloud from .env: Alloy's export credentials and the grafana-operator token (part of just up)
just render-tenants   # render the tenant chart for every tenant and validate it with kubeconform
just render-root      # render every Application of the root chart, the optional ones included, and validate them with kubeconform
just render-grafana   # render the dashboards and alert rules and validate them with kubeconform
just smoke            # after just up: call the gateway as each tenant and check 200, 401, 403, 404, streaming, 429 and tenant attribution in traces, logs and metrics
```

`just cloud-up`, `just chaos` and `just eval` are placeholders until their milestones.

## Rules

1. **Stay in the current milestone.** The open [GitHub milestone](https://github.com/VallejoM/kade/milestones) and its issues set the scope. Do not implement tasks from later milestones or ideas deferred as "Later". No options, flags, files or docs for them either.
2. **Smallest complete change.** Stop at the first option that works: not needed now, already in this repo, a pinned upstream component, a standard tool, and only then new code.
3. **Reuse and search before building.** Check [docs/components.md](docs/components.md). Before adding a component or more than about 50 lines of custom logic, search upstream (GitHub, Artifact Hub, the CNCF landscape) and note the result in the pull request. A new component, library or service needs an ADR.
4. **Docs change with the code.** Update the relevant document in the same change. Architecture changes need an ADR.
5. **Comments only for a non-obvious why or a trap.** Explanations go in the pull request, a README or an ADR.
6. **Say what was not checked.** Every pull request and final reply ends with what was skipped or not verified, and any risk.
7. **Writing style.** English, plain, short sentences, no marketing language.

## Non-negotiables

Never cut these to make a change smaller or faster:

- **Pins.** Images by digest, GitHub Actions by commit SHA with a version comment, Helm charts by version, Python dependencies through `uv` with a lock file. Record new pins in `docs/components.md`.
- **Secrets.** Never in Git or logs. `.env` locally, External Secrets in the cloud.
- **Read-only agent path.** No write tools, write RBAC or write credentials for the agent or its MCP servers.
- **Tenant isolation.** Tenant auth and keys, NetworkPolicies.
- **Telemetry.** OpenTelemetry GenAI attribute names, `kade.` prefix for Kade-specific ones, plain OTLP and no vendor SDKs ([docs/observability.md](docs/observability.md)).
- **Eval ground truth.** Incident labels are written before injection.

## Branches, commits and pull requests

- Branches: `<type>/<short-description>` with a Conventional Commits type (`feat/argocd-bootstrap`, `docs/adr-0012`). The `branch-names` ruleset rejects other names.
- Commits: Conventional Commits, signed off (`git commit -s`).
- One issue, one branch, one pull request. The title is a Conventional Commit: with squash merge it becomes the commit on `main`.
- `main` changes only through pull requests that pass the required checks ([.github/rulesets/](.github/rulesets/)).

## Gotchas

Traps that have already cost time. Add one here when you hit a new one.

- **Never write `main` or this repository's URL in `root/templates/`.** Every reference to this repository uses `{{ .Values.repoURL }}` and `{{ .Values.revision }}`. A hard-coded `main` makes the cluster and CI deploy `main` for that app, and `just argocd-wait` only checks the root's commit, so CI stays green. A pre-commit hook rejects both.
- **Helm 4 applies server-side.** After Argo CD adopts the release, `helm upgrade` conflicts with the `argocd-controller` field manager. `just argocd-reinstall` passes `--force-conflicts` only on Helm 4. CI pins Helm in `platform/local/helm-version`; `just doctor` warns if yours differs.
- **Helm prints large numbers in scientific notation.** Values from YAML are floats, so `{{ .Values.x }}` renders `1000000` as `1e+06`. Pipe integers through `int64` in templates.
- **An empty key in Helm values is null.** `redis:` with nothing under it drops all of the chart's defaults for that key. Delete the key or give it content.
- **Run Helm only once.** After `just up` Argo CD owns its own resources; a second `helm upgrade` fights it. Use `just argocd-reinstall` only to repair.
- **Argo CD polls Git every two to three minutes.** A merged change is not in the cluster at once.
- **Two policies on one target overwrite each other.** Per-tenant `AgentgatewayPolicy` resources attach to the tenant's HTTPRoute, never to the shared Gateway ([ADR-0015](docs/adr/0015-tenant-routes-in-platform-namespace.md)).
- **A route straight to an InferencePool is plain HTTP.** The gateway reads no token usage, so token rate limits never fire and no `gen_ai.*` telemetry is emitted. Route LLM calls through an `AgentgatewayBackend` with `ai.provider.custom.backendRef` to the pool.
- **Patching a resource by hand gets reverted.** To test a change live, turning off auto-sync on its Application is not enough: the ApplicationSet restores it, and the `argocd` and root Applications restore the ApplicationSet controller. In this order: turn off auto-sync on `root-local` and `argocd`, scale `argocd-applicationset-controller` to 0 and wait until its pod is gone, then turn off auto-sync on the tenant's Application. Reverse it afterwards.
- **`Synced` does not mean healthy.** If the repo server is down, applications keep their last status.
- **New metrics are dropped until allowlisted.** Alloy keeps only the metric names in `metricsTuning.includeMetrics` of `platform/gitops/components/observability/values.yaml`. Add a component's metrics there, and check the series count against the budget in [docs/observability.md](docs/observability.md).
- **Dashboards and alert rules reach Grafana only with a token.** Without `GRAFANA_URL` and `GRAFANA_OPERATOR_TOKEN` in `.env`, `just up` does not create the `grafana` Application, and CI never does. `just render-root` and `just render-grafana` are their only checks in CI.
- **Every Grafana folder needs a fixed `spec.uid`.** Without it the grafana-operator uses the resource's Kubernetes uid, which changes with every new cluster. After `just down && just up` the folder from the old cluster is still in Grafana Cloud, the operator marks its uid as inferred, and dashboards and alert rules in it fail with `FolderUIDInferred`. `spec.uid` is immutable: adding it to a running folder needs the resource deleted and recreated.
- **A custom resource without a health check is always Healthy.** Argo CD cannot tell that an operator failed on it. Add a check in `argocd-values.yaml`, as for `Alloy`, and break the resource once to see it turn Degraded.
- **Kade's own Kubernetes labels use the prefix `kade.vallejom.github.io/`** ([ADR-0023](docs/adr/0023-label-prefix.md)), never `kade/`. A running local cluster needs `just down && just up` after a label change in a selector or in `kind-config.yaml`.

## Definition of done for a task

- The change works in local mode (and in cloud mode if it is cloud-specific).
- `just lint` passes; tests pass where they exist.
- Docs, ADRs and version pins are updated.
- The pull request closes its issue (`Closes #N`).
