# Instructions for coding agents

This file tells AI coding agents (Cursor, Claude Code, Codex and others) how to work in this repository. Humans should read [CONTRIBUTING.md](CONTRIBUTING.md).

## What Kade is

A self-hosted, multi-tenant AI platform on Kubernetes with an SRE agent evaluated against injected, labelled incidents. Start with [README.md](README.md), [docs/architecture.md](docs/architecture.md) and [docs/roadmap.md](docs/roadmap.md).

## Where things live

| Path | Contents |
| --- | --- |
| `docs/` | Vision, architecture, ADRs, roadmap, evaluation, observability, security, analysis |
| `platform/infra/terraform/` | Cloud infrastructure (EKS, Karpenter, IAM, S3) |
| `platform/local/` | kind configuration for local mode |
| `platform/gitops/` | Argo CD applications and per-environment Helm values |
| `platform/charts/tenant/` | Helm chart that renders a tenant file into platform resources |
| `tenants/` | Tenant files, validated against `tenants/schema/tenant.schema.json` |
| `workloads/` | Tenant workloads: shop values, `triage-agent`, `knowledge-mcp`, load profiles |
| `chaos/scenarios/` | Incident scenarios with their expected root cause |
| `evals/` | Eval harness, incident schema, examples, reports |
| `dashboards/` | Grafana dashboards as code |
| `knowledge/` | Runbooks and reviewed postmortems |

## Commands

```bash
just            # list all commands
just setup      # install pre-commit hooks
just lint       # run every check CI runs
just doctor     # check the tools local mode needs
just up         # create the local kind cluster
just down       # delete it
```

The remaining platform commands (`just cloud-up`, `just chaos`, `just eval`) are added by their milestones.

## Rules

1. **Stay in the current milestone.** Do not implement tasks from later milestones or from "Later" in the roadmap.
2. **Reuse before building.** Check [docs/components.md](docs/components.md). Do not add a new component, library or service without an ADR.
3. **Pin versions.** Images by digest, GitHub Actions by commit SHA with a version comment, Python dependencies through `uv` with a lock file. Record new pins in `docs/components.md`.
4. **Never commit secrets** and never print them in logs. Use `.env` locally and External Secrets in the cloud.
5. **Agents and MCP servers are read-only.** Do not add write tools, write RBAC or credentials with write access to anything on the agent's path.
6. **Telemetry conventions.** Use OpenTelemetry GenAI attribute names; Kade-specific attributes start with `kade.`. Export with plain OTLP, not vendor SDKs.
7. **Docs change with the code.** Update the relevant document in the same change. Architecture changes need an ADR.
8. **Commits.** Conventional Commits, signed off (`git commit -s`).
9. **Writing style.** English, plain, short sentences, no marketing language.

## Branches and pull requests

- Name branches `<type>/<short-description>`, where the type is a Conventional Commits type: `feat/argocd-bootstrap`, `fix/kind-port-clash`, `docs/adr-0012`. The milestone lives in the issue, not in the branch name. The `branch-names` ruleset rejects other names.
- One issue, one branch, one pull request. The pull request title is a Conventional Commit: with squash merge it becomes the commit on `main`.
- `main` only changes through pull requests that pass the required checks. The rulesets are kept in [.github/rulesets/](.github/rulesets/).

## Definition of done for a task

- The change works in local mode (and in cloud mode if it is cloud-specific).
- `just lint` passes; tests pass where they exist.
- Docs, ADRs and version pins are updated.
- The roadmap checkbox is ticked in the same pull request.
