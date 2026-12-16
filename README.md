# Kade

**A self-hosted, multi-tenant AI platform on Kubernetes, with an SRE agent that is graded against incidents whose root cause is known because the platform caused them.**

[![CI](https://github.com/VallejoM/kade/actions/workflows/ci.yaml/badge.svg)](https://github.com/VallejoM/kade/actions/workflows/ci.yaml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/VallejoM/kade/badge)](https://scorecard.dev/viewer/?uri=github.com/VallejoM/kade)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)
![Status](https://img.shields.io/badge/status-pre--alpha-orange)

> *Kade* is Dutch for quay: the platform along an Amsterdam canal where boats dock, load and leave again. Here, apps and agents dock on one governed AI platform.

## Why

Companies that take AI to production end up building the same thing: one gateway that every model and tool call goes through, with identity, budgets and cost per team; self-hosted inference next to external providers; observability from the agent down to the GPU; and evaluations that decide whether a new model or prompt can ship.

Kade builds that platform from open-source parts, runs real workloads on it, and answers a question most AI SRE demos skip: **how do you know the agent's diagnosis is right?** Kade injects the incidents itself (chaos experiments and feature flags), records the true root cause at injection time, and scores every investigation against it.

## What it does

- **One governed gateway** for LLM, MCP and inference traffic: per-tenant keys, token budgets, rate limits, and failover between self-hosted and external models.
- **Self-hosted inference on spot GPUs**: vLLM behind the Gateway API Inference Extension, autoscaled on queue depth and scaled to zero when idle.
- **Real tenants**: the OpenTelemetry Demo's AI shopping assistant (LangGraph and MCP), an SRE investigation agent, an eval harness and synthetic load, each with its own budget and limits.
- **An SRE agent** that investigates alerts through read-only MCP tools over metrics, logs, traces, Kubernetes state and a runbook knowledge base.
- **Ground-truth evals**: every incident is labelled when it is injected. Investigations are scored on root cause, evidence, consistency, time and cost, and a CI gate blocks regressions.
- **OpenTelemetry end to end**: one trace from the chat message or the alert, through the agent and the gateway, to the model server, correlated with GPU metrics.

## Architecture

![Kade v1 architecture](docs/assets/architecture.svg)

Details in [docs/architecture.md](docs/architecture.md). Every technology choice is recorded as an [architecture decision](docs/adr/README.md).

## Status

**Pre-alpha.** Release 0.2.0 runs in local mode only. `just up` creates a kind cluster, installs Argo CD and deploys the Gateway API and Inference Extension CRDs through an app-of-apps, at the Git revision you choose. `just down` deletes the cluster. Tenant files set budgets in tokens, and chaos scenarios and incident labels are checked against JSON schemas.

Milestone M1 (local platform) is in progress, not finished. Workloads, dashboards, the knowledge base and Terraform are planned for later milestones. Progress is tracked in the [GitHub milestones](https://github.com/VallejoM/kade/milestones) and the [changelog](CHANGELOG.md).

## Principles

1. **Reuse first.** Kade integrates and operates existing open-source projects. It only builds what does not exist yet: the tenant model, the SRE agent, the knowledge service, the incident labeller and the eval harness. See [docs/components.md](docs/components.md).
2. **OpenTelemetry native.** Every component emits OTLP following the GenAI semantic conventions, so the observability backend is replaceable.
3. **Everything as code.** Infrastructure, tenants, dashboards, alerts, incidents and evals live in Git and are applied by GitOps.
4. **Every milestone ships.** Each milestone ends with something that runs and something that is published.
5. **Honest evaluation.** Deterministic checks before LLM judges, ground truth from the injector rather than from the author, external benchmarks and a third-party baseline.

## Repository layout

```text
kade/
  docs/                  vision, architecture, decisions (ADRs), evaluation, analysis
  platform/
    infra/terraform/     cloud mode: VPC, EKS, Karpenter, IAM, S3
    local/               local mode: kind cluster, no GPU
    gitops/              Argo CD app-of-apps and per-environment values
    charts/tenant/       Helm chart: tenant file -> gateway policies, budgets, alerts, dashboard
  tenants/               one YAML file per tenant; onboarding is a pull request
  workloads/
    shop/                OpenTelemetry Demo values (product tenant)
    triage-agent/        SRE investigation agent (Python, Pydantic AI)
    knowledge-mcp/       runbook and postmortem retrieval over MCP (pgvector)
    load/                GuideLLM load profiles
  chaos/                 incident scenarios with their expected root cause
  evals/                 eval harness, incident label schema, reports
  dashboards/            Grafana dashboards as code
  knowledge/             runbooks and reviewed postmortems indexed by knowledge-mcp
  tests/                 checks that do not belong to one component, such as invalid schema fixtures
```

## Documentation

| Document | What it answers |
| --- | --- |
| [Vision and goals](docs/vision.md) | What Kade is for, what v1 must look like, what is out of scope |
| [Architecture](docs/architecture.md) | Components, request flows, tenancy, deployment modes, failure modes |
| [Components and reuse map](docs/components.md) | Which open-source project covers each capability, and what Kade builds itself |
| [Evaluation](docs/evaluation.md) | How investigations are scored against injected incidents |
| [Observability](docs/observability.md) | Telemetry model, semantic conventions, dashboards, SLOs |
| [Security](docs/security.md) | Threat model and controls |
| [Decisions (ADRs)](docs/adr/README.md) | Why each technology was chosen over the alternatives |
| [Prior art](docs/analysis/prior-art.md) | Similar projects and how Kade relates to them |

## Built on

Kade stands on these projects: [Kubernetes](https://kubernetes.io), [kind](https://kind.sigs.k8s.io), [Amazon EKS](https://aws.amazon.com/eks/), [Karpenter](https://karpenter.sh), [NVIDIA GPU Operator](https://github.com/NVIDIA/gpu-operator), [agentgateway](https://agentgateway.dev), [Gateway API Inference Extension](https://gateway-api-inference-extension.sigs.k8s.io), [llm-d](https://llm-d.ai), [vLLM](https://docs.vllm.ai), [KEDA](https://keda.sh), [OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo), [Pydantic AI](https://ai.pydantic.dev), [HolmesGPT](https://github.com/robusta-dev/holmesgpt), [Grafana MCP server](https://github.com/grafana/mcp-grafana), [Kubernetes MCP server](https://github.com/containers/kubernetes-mcp-server), [CloudNativePG](https://cloudnative-pg.io) and [pgvector](https://github.com/pgvector/pgvector), [Chaos Mesh](https://chaos-mesh.org), [GuideLLM](https://github.com/vllm-project/guidellm), [Grafana Alloy](https://grafana.com/docs/alloy/latest/), [Grafana Cloud](https://grafana.com/products/cloud/), [o11y-bench](https://github.com/grafana/o11y-bench), [Argo CD](https://argo-cd.readthedocs.io) and [Terraform](https://www.terraform.io).

## Contributing

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. This project follows the [Code of Conduct](CODE_OF_CONDUCT.md). To report a vulnerability, see [SECURITY.md](SECURITY.md).

## License

[Apache License 2.0](LICENSE).
