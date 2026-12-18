<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo-dark.svg">
    <img alt="Kade" src="docs/assets/logo-light.svg" width="300">
  </picture>
</h1>

<p align="center">
  <strong>An AI platform that breaks itself on purpose, so its SRE agent can be graded.</strong>
</p>

<p align="center">
  Self-hosted and multi-tenant on Kubernetes. One gateway governs every model and tool call,<br>and every incident is labelled before it is injected.
</p>

<p align="center">
  <a href="https://github.com/VallejoM/kade/actions/workflows/ci.yaml"><img alt="CI" src="https://github.com/VallejoM/kade/actions/workflows/ci.yaml/badge.svg"></a>
  <a href="https://github.com/VallejoM/kade/actions/workflows/local-mode.yaml"><img alt="Local mode" src="https://github.com/VallejoM/kade/actions/workflows/local-mode.yaml/badge.svg"></a>
  <a href="https://scorecard.dev/viewer/?uri=github.com/VallejoM/kade"><img alt="OpenSSF Scorecard" src="https://api.scorecard.dev/projects/github.com/VallejoM/kade/badge"></a>
  <a href="https://github.com/VallejoM/kade/releases"><img alt="Release" src="https://img.shields.io/github/v/release/VallejoM/kade?sort=semver"></a>
  <a href="LICENSE"><img alt="License: Apache-2.0" src="https://img.shields.io/badge/license-Apache--2.0-blue"></a>
  <img alt="Status: pre-alpha" src="https://img.shields.io/badge/status-pre--alpha-orange">
</p>

<p align="center">
  <a href="#quickstart">Quickstart</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="docs/architecture.md">Architecture</a> ·
  <a href="docs/adr/README.md">Decisions</a> ·
  <a href="#roadmap">Roadmap</a> ·
  <a href="#security">Security</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

---

Companies that take AI to production end up building the same thing: one gateway for every model and tool call, with identity, budgets and cost per team; self-hosted inference next to external providers; observability from the agent down to the GPU; and evaluations that decide whether a new model or prompt can ship. Kade builds that platform from open-source parts, runs real workloads on it, and answers a question most AI SRE demos skip: **how do you know the agent's diagnosis is right?**

- **It grades its own agent.** The platform injects each incident and writes down the root cause before injection. Every investigation is scored against that label, not against what looks plausible.
- **Every call has an owner.** LLM, MCP and inference traffic goes through one gateway with tenant keys, model allowlists and token limits. Tenant namespaces cannot reach a provider directly.
- **Onboarding is a pull request.** A tenant is one YAML file. Argo CD renders its namespace, network policies, route and gateway policies.
- **One trace from agent to GPU.** OpenTelemetry GenAI conventions and plain OTLP, with the tenant on every span. No vendor SDKs.
- **The agent can only read.** No write tools, write RBAC or write credentials for the agent or its MCP servers. It diagnoses; it does not change the cluster.

> [!NOTE]
> Kade is pre-alpha. Local mode runs today: the gateway, simulated model servers and four tenants on kind. The SRE agent, chaos scenarios and cloud mode come in later [milestones](#roadmap).

---

## Quickstart

<p align="center">
  <img alt="just smoke calls the gateway as each tenant and gets 200, 401, 403, 404 and 429 where expected" src="docs/assets/demo.gif" width="800">
</p>

Local mode runs on a laptop with Docker (8 GiB of memory or more), [kind](https://kind.sigs.k8s.io), kubectl, helm and [just](https://just.systems). No GPU is needed. Versions and troubleshooting are in [platform/local](platform/local/README.md).

```bash
git clone https://github.com/VallejoM/kade && cd kade
just doctor   # check Docker, kind, kubectl and helm
just up       # create a kind cluster, install Argo CD and sync the platform from Git
just smoke    # call the gateway as each tenant: 200, 401, 403, 404, streaming and 429
just down     # delete the cluster
```

`just up` waits until every Argo CD Application is Synced and Healthy. `KADE_REVISION=<branch or SHA> just up` deploys another revision instead of `main`. CI runs the same steps on every pull request that changes the platform.

<details>
<summary><strong>Output of <code>just smoke</code> in a CI run</strong></summary>

```text
ok   200 evals: chat completion
ok   200 load: chat completion
ok   200 shop: chat completion
ok   200 sre: chat completion
ok   200 shop: list models
ok   401 shop: no key
ok   401 shop: sre's key
ok   403 shop: model not allowed
ok   404 shop: wrong method
ok   404 no tenant prefix
ok   200 shop: streaming
ok   usage in the stream although the client did not ask for it
ok   429 shop: after 112 streamed requests of 606 tokens against 60000 per minute
ok   200 sre: still served while shop is limited
all checks passed
```

</details>

<details>
<summary><strong>Send a request as a tenant</strong></summary>

`just up` writes one gateway key per tenant to `.env`. The answer comes from a simulated model server.

```bash
source .env
kubectl port-forward -n kade-gateway svc/kade 8080:80 &
curl http://127.0.0.1:8080/tenants/shop/v1/chat/completions \
  -H "Authorization: Bearer $KADE_TENANT_KEY_SHOP" \
  -H 'Content-Type: application/json' \
  -d '{"model":"kade-default","messages":[{"role":"user","content":"hello"}]}'
```

Without the key the gateway returns 401, with a model the tenant may not use 403, and over the tenant's token limit 429.

</details>

<details>
<summary><strong>Add a tenant</strong></summary>

Onboarding is a pull request with one file. The [tenant chart](platform/charts/tenant/README.md) renders it; the schema in [`tenants/schema/`](tenants/schema/tenant.schema.json) validates it.

```yaml
apiVersion: kade/v1alpha1
kind: Tenant
metadata:
  name: shop
spec:
  owner: shop-team
  purpose: Shopping assistant and product-review summaries in the OpenTelemetry Demo
  priority: interactive
  models:
    allowed: [kade-default, kade-eu]
    default: kade-default
  limits:
    tokensPerMinute: 60000
    tokensPerHour: 1000000
  budget:
    externalTokensPerHour: 200000
```

The full file, with the optional fields, is [`tenants/shop.yaml`](tenants/shop.yaml).

</details>

## What runs today

| Capability | What it means | Status |
| --- | --- | --- |
| **One governed gateway** | Every LLM, MCP and inference call goes through [agentgateway](https://agentgateway.dev), with per-tenant keys, model allowlists, token rate limits and failover to an external provider | Keys, allowlists and rate limits run in local mode. Failover: M3 |
| **Self-service tenants** | A tenant is one YAML file in [`tenants/`](tenants/README.md). Merging it creates a namespace, network policies, a route and gateway policies through Argo CD | Runs in local mode. Budget alerts and a dashboard per tenant: M6 |
| **Inference behind the Gateway API** | Model servers sit behind an InferencePool with the llm-d endpoint picker. Locally they are simulators; in the cloud, vLLM on a spot GPU, scaled to zero when idle | Simulators run in local mode. vLLM on GPU: M3 |
| **OpenTelemetry end to end** | One trace from the chat message or the alert, through the agent and the gateway, to the model server, with the tenant on every span | Gateway spans carry the tenant. Export to Grafana Cloud: in progress (M1) |
| **Real tenants** | The OpenTelemetry Demo's AI shopping assistant, the SRE agent, the eval harness and synthetic load, each with its own budget | M2 to M5 |
| **SRE agent** | `triage-agent` investigates alerts through read-only MCP tools over metrics, logs, traces, Kubernetes state and runbooks | M4 |
| **Ground-truth evals** | Each incident is labelled before injection. Investigations are scored on root cause, evidence, consistency, time and cost, and a CI gate blocks regressions | Label and scenario schemas checked in CI. Scorer: M4. Report and gate: M5 |

---

## How it works

### Architecture

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/architecture-dark.svg">
  <img alt="Kade v1 architecture: tenants call agentgateway, which routes to model serving and read-only MCP tools; chaos scenarios feed labelled incidents to the evals; everything sends OpenTelemetry to Grafana" src="docs/assets/architecture.svg">
</picture>

Components, request flows, tenancy and failure modes are in [docs/architecture.md](docs/architecture.md). Every technology choice is recorded as an [architecture decision](docs/adr/README.md).

### A model request

A tenant never talks to a model server. The gateway checks who is calling and what they may use, the endpoint picker chooses a replica, and the gateway counts the tokens in the response against the tenant's limit.

```mermaid
sequenceDiagram
    autonumber
    participant T as Tenant workload
    participant G as agentgateway
    participant E as Endpoint picker (llm-d)
    participant M as Model server
    T->>G: chat completion with the tenant key
    G->>G: key (401), model allowlist (403), token limit (429)
    G->>E: which replica?
    E-->>G: a replica, scored on queue depth and KV cache
    G->>M: forward the request
    M-->>G: response with token usage
    G-->>T: response
    Note over G: span and metrics with gen_ai.* attributes and the tenant
```

In local mode the model servers are simulators. Failover to an external provider and vLLM on a GPU (both M3) slot in behind the same route.

### How the agent is graded

In a real incident the true root cause is often unknown, so an agent cannot be graded. Kade causes the incidents itself and writes down the answer first.

```mermaid
flowchart LR
    L["Label written<br>before injection"] --> I["Fault injected,<br>alert fires"]
    I --> T["triage-agent<br>investigates"]
    T -- verdict --> SC{"Scorer"}
    L -. "ground truth" .-> SC
    SC --> R["Accuracy, evidence,<br>time, cost"]
```

Root cause and evidence are checked with exact rules; an LLM judge only scores the explanation. Every scenario runs three times, and a third-party agent (HolmesGPT) and an external benchmark (o11y-bench) keep the numbers honest. Details in [docs/evaluation.md](docs/evaluation.md).

---

## Roadmap

| Milestone | Scope | State |
| --- | --- | --- |
| **M1** Local platform | Gateway in front of simulated model servers, with tenants, budgets and telemetry, on a laptop and in CI | Done (v0.3.0) |
| **M2** | The OpenTelemetry Demo and its AI assistant as the first real tenant | Planned |
| **M3** | Cloud mode on EKS: Karpenter, a spot GPU, vLLM scaled from zero, load tests, model routing and failover to the EU provider | Planned |
| **M4** | `triage-agent`, read-only MCP servers, the first chaos scenarios and the scorer | Planned |
| **M5** | Runbook retrieval, at least ten scenarios, the eval report and the CI gate | Planned |
| **M6** | Tenant chart v1 with budget alerts and a dashboard per tenant, and the v1.0 release | Planned |

Progress is tracked in the [GitHub milestones](https://github.com/VallejoM/kade/milestones) and the [changelog](CHANGELOG.md).

## Security

- **Tenant isolation.** Each tenant namespace starts from deny-all and may only reach DNS, the gateway and the telemetry collector: no internet, no model servers, no other tenants. Keys are per tenant, and the routes and limits live in the platform namespace, where a tenant cannot edit them ([ADR-0015](docs/adr/0015-tenant-routes-in-platform-namespace.md)).
- **Read-only agent path.** No write tools, write RBAC or write credentials for the agent or its MCP servers.
- **Secrets stay out of Git.** `.env` locally, External Secrets in the cloud (M3). gitleaks runs on every pull request.
- **Pinned supply chain.** Images by digest, GitHub Actions by commit SHA, Helm charts by version, all recorded in [docs/components.md](docs/components.md). zizmor and actionlint check the workflows.

The threat model is in [docs/security.md](docs/security.md). To report a vulnerability, see [SECURITY.md](SECURITY.md).

## FAQ

<details>
<summary><strong>Do I need a GPU?</strong></summary>

No. Local mode replaces the model servers with [llm-d-inference-sim](https://github.com/llm-d/llm-d-inference-sim) replicas on kind. Cloud mode (M3) runs vLLM on one spot NVIDIA L4 and scales it to zero when idle.

</details>

<details>
<summary><strong>What does it cost to run?</strong></summary>

Local mode costs nothing beyond the tokens you send to an external model provider. Cloud mode runs in sessions and is destroyed afterwards; the target for all of v1 is under 150 EUR of cloud spend ([vision](docs/vision.md#constraints)).

</details>

<details>
<summary><strong>How is this different from HolmesGPT or k8sgpt?</strong></summary>

Kade is not another SRE agent. It is the platform the agents run on and the method to grade them. HolmesGPT runs on Kade as a baseline and is scored against the same incidents as Kade's own `triage-agent`. k8sgpt explains cluster state rather than investigating incidents from telemetry. See [prior art](docs/analysis/prior-art.md).

</details>

<details>
<summary><strong>Why agentgateway and not LiteLLM?</strong></summary>

agentgateway covers LLM, MCP and inference traffic in one data plane and implements the Gateway API Inference Extension. LiteLLM has wider adoption and budgets in currency, but no Inference Extension support. Clients only use the OpenAI-compatible API, so the gateway can be swapped ([ADR-0003](docs/adr/0003-ai-gateway.md)).

</details>

<details>
<summary><strong>Can I run it in production?</strong></summary>

No. Kade is a reference implementation and a lab. High availability, multi-region and production identity (SSO, OIDC federation) are [out of scope for v1](docs/vision.md#non-goals-for-v1).

</details>

---

## Principles

1. **Reuse first.** Kade integrates and operates existing open-source projects. It only builds what does not exist yet: the tenant model, the SRE agent, the knowledge service, the incident labeller and the eval harness. See [docs/components.md](docs/components.md).
2. **OpenTelemetry native.** Every component emits OTLP following the GenAI semantic conventions, so the observability backend is replaceable.
3. **Everything as code.** Infrastructure, tenants, dashboards, alerts, incidents and evals live in Git and are applied by GitOps.
4. **Every milestone ships.** Each milestone ends with something that runs and something that is published.
5. **Honest evaluation.** Deterministic checks before LLM judges, ground truth from the injector rather than from the author, external benchmarks and a third-party baseline.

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

<details>
<summary>Kade integrates these open-source projects and services.</summary>

| Area | Projects |
| --- | --- |
| Platform | [Kubernetes](https://kubernetes.io), [kind](https://kind.sigs.k8s.io), [Amazon EKS](https://aws.amazon.com/eks/), [Karpenter](https://karpenter.sh), [NVIDIA GPU Operator](https://github.com/NVIDIA/gpu-operator), [Argo CD](https://argo-cd.readthedocs.io), [Terraform](https://www.terraform.io) |
| AI traffic and inference | [agentgateway](https://agentgateway.dev), [Gateway API Inference Extension](https://gateway-api-inference-extension.sigs.k8s.io), [llm-d](https://llm-d.ai), [vLLM](https://docs.vllm.ai), [KEDA](https://keda.sh), [GuideLLM](https://github.com/vllm-project/guidellm) |
| Agents and knowledge | [Pydantic AI](https://ai.pydantic.dev), [HolmesGPT](https://github.com/robusta-dev/holmesgpt), [Grafana MCP server](https://github.com/grafana/mcp-grafana), [Kubernetes MCP server](https://github.com/containers/kubernetes-mcp-server), [CloudNativePG](https://cloudnative-pg.io), [pgvector](https://github.com/pgvector/pgvector) |
| Observability | [OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo), [Grafana Alloy](https://grafana.com/docs/alloy/latest/), [Grafana Cloud](https://grafana.com/products/cloud/) |
| Chaos and evaluation | [Chaos Mesh](https://chaos-mesh.org), [o11y-bench](https://github.com/grafana/o11y-bench) |

</details>

---

## Contributing

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. This project follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## The name

*Kade* is Dutch for quay: the platform along an Amsterdam canal where boats dock, load and leave again. Here, apps and agents dock on one governed AI platform.

## License

[Apache License 2.0](LICENSE).
