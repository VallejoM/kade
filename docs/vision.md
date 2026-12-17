# Vision and goals

## Problem

Teams that put AI into production meet the same problems in roughly the same order:

1. **Ungoverned access.** Every team calls model providers directly, with its own keys. Nobody knows the cost per team, and nothing stops one team from exhausting a shared quota.
2. **Inference cost and capacity.** Self-hosting open-weight models on GPUs is cheaper and keeps data in-house, but GPUs are expensive when idle, slow to start, and easy to saturate.
3. **Opaque agents.** An agent turns one request into many model calls and tool calls. Without end-to-end tracing it is impossible to tell why an answer was slow, expensive or wrong.
4. **Unverifiable quality.** AI SRE agents promise root-cause analysis, but in a real incident the true root cause is often unknown, so the agent cannot be graded and regressions go unnoticed.

The common answer in industry is an internal AI platform: a gateway that all AI traffic goes through, shared inference, observability and an evaluation process. Kade is an open, reproducible version of that platform, built to learn how it works and to show it working.

## Who it is for

| Persona | What they get from Kade |
| --- | --- |
| Platform engineer | A reference implementation of an AI platform on Kubernetes, built from open-source parts, with every decision explained |
| Product team (tenant) | A single OpenAI-compatible endpoint, MCP tools, a budget and a dashboard, without managing keys or GPUs |
| SRE / on-call | An agent that investigates alerts and explains the probable root cause with evidence |
| Engineering leadership | Cost per team and per investigation, time to root cause, measured accuracy, and an audit trail of AI usage |
| The author | Hands-on depth in AI infrastructure, agents and AI observability, and a public project to discuss in interviews and talks |

## Goals and success criteria

| ID | Goal | Success criterion |
| --- | --- | --- |
| G1 | **Governed access.** Every model and tool call from a tenant passes through one gateway. | Tenant namespaces have no direct egress to model providers. 100% of tenant model traffic appears in gateway telemetry. A tenant over budget receives HTTP 429 and an alert fires. |
| G2 | **Cost-aware self-hosted inference.** | vLLM runs on spot GPU nodes, autoscaled on queue depth, at zero replicas when idle. A published benchmark compares cost per million tokens and latency, self-hosted versus API. Cold start time is measured and documented. |
| G3 | **End-to-end observability.** | One trace spans chat message or alert, agent, gateway, model server and MCP tools. Every span and metric carries the tenant. From a slow investigation you reach the GPU saturation that caused it in three clicks or fewer. |
| G4 | **Trustworthy agent evaluation.** | At least 25 labelled incidents across at least 10 scenario types. A reproducible report gives root-cause accuracy, evidence recall, Pass^3, time to root cause and cost per investigation, plus a RAG ablation and a third-party baseline. Agent changes are gated in CI. |
| G5 | **Self-service tenancy.** | A new tenant is one pull request with one YAML file. Merging it creates keys, policies, budget alerts and a dashboard, with no manual `kubectl`. |
| G6 | **Visible and reusable.** | Public repository with documentation and a v1.0 release, a short demo video, a written eval report, a talk submitted or given, and at least one upstream contribution accepted. |

## Non-goals for v1

- Training or fine-tuning models.
- Multi-GPU or multi-node inference (tensor parallelism, prefill/decode disaggregation).
- High availability, multi-region, or production-grade identity (SSO, OIDC federation).
- A custom web UI. Grafana is the user interface.
- Remediation. The SRE agent is read-only: it diagnoses and explains, it does not change the cluster.
- Being a product or a framework other people depend on. Kade is a reference implementation and a lab.

Decided against during the build (gap review of 16 December 2026), because they cost more than they teach:

- Unit and snapshot tests for Helm templates (helm-unittest). `just render-tenants` (render plus kubeconform) and the CI smoke test cover the tenant chart.
- One Argo CD AppProject per tenant. Tenants only supply values to a fixed chart, so the project boundary adds little; the `default` project's risk is accepted for v1.
- Monitoring of Argo CD beyond one alert rule. The repo server's availability is one rule on the dashboard of issue #15, not a separate project.
- A global rate-limit service for daily and monthly token budgets (issue #12). Clusters live for a session, so its counters would reset with them; the gateway enforces per-minute and per-hour limits, and each external provider caps monthly spend ([ADR-0022](adr/0022-budget-windows.md)).

## What v1 looks like when it is finished

- `just up` starts **local mode** on a laptop (kind, simulated model servers, an external API for real answers), and `just cloud-up` / `just cloud-down` create and destroy **cloud mode** on EKS with a spot GPU.
- Four tenants (`shop`, `sre`, `evals`, `load`) run with enforced keys, budgets and rate limits, defined as files in `tenants/`.
- The OpenTelemetry Demo's AI assistant answers shoppers through the gateway, using the self-hosted model with failover to an external provider.
- Breaking something (a chaos scenario or a demo feature flag) raises an alert; `triage-agent` investigates through read-only MCP tools, posts its verdict as a Grafana annotation, and the eval harness scores it against the label written at injection time.
- Five dashboards exist as code: platform overview per tenant, gateway and cost, inference and GPU, investigations, evals.
- The documentation covers architecture, decisions, runbooks, postmortems of every scenario, a threat model, and an executive one-pager.
- The eval report, a three-minute video and the talk material are published, and the repository has a v1.0 release.

## Constraints

- One maintainer working roughly 8 to 12 hours a week, alongside a full-time job.
- Personal budget. Target: under 150 EUR of cloud spend for the whole of v1. Cloud mode runs in sessions and is destroyed afterwards.
- One GPU at a time (NVIDIA L4, 24 GB). Multi-replica behaviour is shown with simulated model servers.
- Open-source components only, plus the Grafana Cloud free tier and pay-per-token APIs under a hard budget.

## The pitch

**One line.** I built Kade, a multi-tenant AI platform on Kubernetes: one gateway for every model and tool call, self-hosted inference on spot GPUs, and an SRE agent graded against incidents the platform injects itself, all traced with OpenTelemetry.

**Thirty seconds.** Every company with AI in production ends up building an internal AI platform. I built one from open-source parts, ran real agents on it, and solved the part most demos skip: proving the agent's diagnosis is right. Kade breaks itself on purpose, records the true root cause, and scores every investigation for accuracy, time and cost. A CI gate blocks any model or prompt change that makes the agent worse.

**For executives.** Every AI call goes through one point with identity, budget and an audit log. We know what each team spends, what an investigation costs, how fast the agent finds the cause, and how often it is right, measured, not estimated.
