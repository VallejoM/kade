# Architecture

This document describes Kade v1. Each technology choice links to the decision record that justifies it. Component versions are pinned in [components.md](components.md) when a component is first deployed.

![Kade v1 architecture](assets/architecture.svg)

## Layers

| Layer | Responsibility | Main components | Decision |
| --- | --- | --- | --- |
| Tenants | Apps and agents that consume AI | OpenTelemetry Demo (shop), `triage-agent` and HolmesGPT (sre), eval harness (evals), GuideLLM (load) | [ADR-0006](adr/0006-workloads.md), [ADR-0007](adr/0007-sre-agent-framework.md) |
| Gateway | Identity, policy, routing and telemetry for LLM, MCP and inference traffic | agentgateway | [ADR-0003](adr/0003-ai-gateway.md) |
| Model serving | Self-hosted inference and external providers | vLLM, Gateway API Inference Extension (InferencePool), llm-d router as endpoint picker, KEDA; external APIs | [ADR-0004](adr/0004-inference-serving.md), [ADR-0005](adr/0005-default-model.md) |
| Tools | Read-only access to telemetry, cluster state and knowledge over MCP | Grafana MCP server, Tempo MCP server, Kubernetes MCP server, `knowledge-mcp` | [ADR-0010](adr/0010-knowledge-service.md) |
| Chaos and ground truth | Inject incidents and record their true root cause | Chaos Mesh, OpenTelemetry Demo feature flags (flagd), platform scripts, incident labeller | [ADR-0008](adr/0008-evaluation-ground-truth.md) |
| Evals | Score investigations, gate changes, publish reports | Eval harness (pydantic-evals), o11y-bench for external comparison | [ADR-0008](adr/0008-evaluation-ground-truth.md) |
| Telemetry | Collect, process and store traces, metrics and logs | OpenTelemetry SDKs, Grafana Alloy, Grafana Cloud | [ADR-0009](adr/0009-telemetry.md) |
| Infrastructure and delivery | Clusters, nodes, GPUs, deployment | kind (local), EKS with Karpenter and NVIDIA GPU Operator (cloud), Terraform, Argo CD | [ADR-0002](adr/0002-reference-cloud.md), [ADR-0011](adr/0011-delivery.md) |

## Key flows

### 1. A model request

1. A tenant workload sends an OpenAI-compatible request to the gateway with its tenant key. Tenant namespaces can only reach the gateway; a NetworkPolicy blocks direct egress to providers.
2. The gateway authenticates the key, checks that the requested model is allowed for the tenant, and applies the token rate limit and the token budget.
3. The route sends the request to the self-hosted pool first. The InferencePool asks the endpoint picker (llm-d router) which vLLM pod should serve it, based on queue depth and KV-cache state.
4. If the pool has no ready endpoint or returns errors, the gateway fails over to the external provider allowed for that tenant.
5. The gateway parses token usage from the response, updates the budget counters, and emits a span and metrics with `gen_ai.*` attributes and the tenant.
6. vLLM emits its own server-side spans and metrics (queue time, time to first token, KV-cache usage), and DCGM emits GPU metrics for the node.

### 2. A tool call over MCP

1. An agent calls a tool through the gateway's MCP endpoint. The gateway federates several MCP servers behind one endpoint.
2. The gateway checks that the tenant may use that server and that tool (allowlist), then forwards the call.
3. MCP servers run read-only: the Grafana MCP server in read-only mode with a viewer service account, the Kubernetes MCP server with `--read-only` and a `view` role, `knowledge-mcp` with a read-only database role.
4. Trace context travels with the call (HTTP headers, or the MCP `_meta` field where the transport has no headers), so the tool span joins the agent's trace.

### 3. An investigation

1. An alert fires in Grafana (for example: time to first token above SLO for a tenant, or error rate above SLO in the shop).
2. A webhook creates a Kubernetes Job that runs `triage-agent` with the alert payload.
3. The agent plans, calls tools (metrics, logs, traces, Kubernetes events, runbooks), and stops when it reaches a verdict or exhausts its step and token budget.
4. The verdict is structured: affected component, cause class, evidence (queries, trace IDs, events), confidence, and a short explanation.
5. The verdict is posted as a Grafana annotation and stored as an eval record. A notification (Slack or a GitHub issue) is optional.

### 4. The incident and evaluation loop

1. A chaos scenario runs (`just chaos <scenario>`). Before injecting, the labeller writes the incident label: scenario, target, injection time, expected root cause and expected evidence ([schema](../evals/schema/incident.schema.json)).
2. The fault produces symptoms, an alert fires, and flow 3 runs.
3. The scorer compares the verdict with the label: deterministic checks first, then evidence recall, then an LLM judge for the quality of the explanation. Each scenario runs three times to measure consistency (Pass^3).
4. Scores are emitted as metrics and as evaluation events, and the eval report is regenerated.
5. When the verdict is correct, the harness drafts a postmortem. After human review it is merged into `knowledge/`, where `knowledge-mcp` can retrieve it in future investigations.

### 5. Tenant onboarding

1. A pull request adds `tenants/<name>.yaml` ([format](../tenants/README.md)).
2. CI validates the file against the JSON schema.
3. After merge, Argo CD renders the tenant chart. Today (M1): namespace, NetworkPolicies, route and gateway policy (key, model allowlist, token limits). Later: external routing and external token limit (#10), key created on merge (#44), priority (M3), MCP allowlist (M4), budget and SLO alerts and a dashboard (M6). The [tenant chart README](../platform/charts/tenant/README.md#renders) tracks each field.

## Tenancy model

| Tenant | Workload | Priority | Models | Notes |
| --- | --- | --- | --- | --- |
| `shop` | OpenTelemetry Demo: chatbot, LangGraph agent, MCP server | interactive | self-hosted default, external failover | The product team. Realistic user-facing AI traffic and a microservice app to break. |
| `sre` | `triage-agent` and HolmesGPT | interactive | self-hosted default, external failover | Investigates alerts. Only tenant allowed to call the telemetry and Kubernetes MCP servers. |
| `evals` | Eval harness and LLM judge | batch | judge model (external), self-hosted | Runs many requests at low priority. Intentionally a noisy neighbour, to prove isolation. |
| `load` | GuideLLM | batch | self-hosted only | Synthetic traffic for benchmarks and capacity tests. |

Isolation mechanisms: one namespace per tenant, NetworkPolicy allowing egress only to the gateway, one key per tenant, per-tenant token rate limits and budgets, MCP allowlists, and request priority (interactive before batch) when the inference pool is saturated.

## Deployment modes

| Concern | Local mode | Cloud mode |
| --- | --- | --- |
| Cluster | kind on a laptop | Amazon EKS, created and destroyed per session with Terraform |
| Nodes | Docker containers | Karpenter NodePools: system (on-demand), CPU spot, GPU spot (taint `nvidia.com/gpu`) |
| Model servers | `llm-d-inference-sim` replicas (no GPU, real vLLM metrics surface) | vLLM on one NVIDIA L4 (g6 family), scaled to zero when idle |
| Real answers | External API through the gateway | Self-hosted model, external API as failover |
| GPU stack | None | NVIDIA GPU Operator (device plugin, DCGM exporter) |
| Telemetry backend | Grafana Cloud (or a local `grafana/otel-lgtm` container offline) | Grafana Cloud |
| Secrets | Local `.env` file, never committed | External Secrets Operator with AWS Secrets Manager |
| Cost | API tokens only | Per hour of EKS control plane, nodes and GPU while the session lasts |

Local mode is the default development loop and must stay green in CI. Cloud mode exists for real GPU behaviour, benchmarks and demos.

## Cluster layout

| Namespace | Contents |
| --- | --- |
| `kade-gateway` | agentgateway |
| `kade-inference` | vLLM pods, InferencePool, endpoint picker, KEDA scaled object |
| `kade-mcp` | Grafana, Tempo and Kubernetes MCP servers, `knowledge-mcp` |
| `kade-knowledge` | PostgreSQL with pgvector (CloudNativePG) |
| `kade-chaos` | Chaos Mesh, incident labeller |
| `kade-observability` | Grafana Alloy, grafana-operator |
| `tenant-shop`, `tenant-sre`, `tenant-evals`, `tenant-load` | Tenant workloads |
| `argocd`, `karpenter`, `gpu-operator`, `keda`, `external-secrets` | Platform add-ons |

## Failure modes

Each failure mode is also a chaos scenario, so the platform's behaviour under it is measured, not assumed.

| Failure | Detection | Expected platform behaviour | Scenario |
| --- | --- | --- | --- |
| vLLM pod killed | Pool endpoints drop, gateway upstream errors | Failover to external provider; KEDA or the Deployment restores the pod | `platform-vllm-pod-kill` |
| GPU spot interruption | Karpenter interruption event, node drained | Same as above, plus Karpenter provisions a replacement node | `platform-gpu-spot-interruption` |
| KV cache saturation | `vllm:kv_cache_usage_perc` high, queue grows, TTFT rises | Batch tenants slowed before interactive ones; KEDA adds capacity if allowed | `platform-kv-cache-saturation` |
| External provider errors or latency | Gateway upstream 5xx and latency by provider | Retries within limits; self-hosted route unaffected | `platform-provider-degraded` |
| Tenant over budget | 429 rate per tenant | Only that tenant is throttled; budget alert fires | `platform-tenant-budget-exhausted` |
| Bad configuration rollout | Argo CD sync, error rate after deploy | Detected and attributed to the change; rollback is manual (agent is read-only) | `platform-bad-route-config` |
| Endpoint picker down | Pool routing errors | Behaviour follows the pool's failure mode setting (fail open or fail closed), documented | `platform-epp-down` |
| Shop service failure | Shop error rate and latency SLOs | Agent finds the failing service and cause | `shop-*` scenarios (feature flags) |
| Shop agent runaway | Shop token rate, 429 for shop only | Only the shop tenant is throttled; budget alert fires | `shop-agent-runaway` |

## Security

Summary: per-tenant keys, default-deny egress, read-only MCP servers with least-privilege identities, allowlisted tools, prompt and response guards at the gateway, images pinned by digest, dependencies locked by hash. Telemetry content is treated as untrusted input to the agent (prompt injection through logs is an explicit threat). Full model in [security.md](security.md).

## Observability

Summary: OpenTelemetry SDKs and native instrumentation everywhere, GenAI semantic conventions pinned to a known revision, tenant carried as baggage and copied to spans and metrics, Alloy as the single pipeline, Grafana Cloud as the backend. Full model in [observability.md](observability.md).

## Cost model

| Item | When it costs | Control |
| --- | --- | --- |
| EKS control plane | Every hour the cluster exists | Session-based: `just cloud-down` and a scheduled destroy job |
| GPU node (L4, spot) | Every hour the node runs | Karpenter consolidation and KEDA scale to zero |
| CPU nodes | Every hour they run | Spot, small instance types, consolidation |
| External APIs | Per token | Per-tenant hourly token limits at the gateway, a monthly spending limit at each provider, EUR reported from telemetry ([ADR-0014](adr/0014-tenant-budgets-in-tokens.md), [ADR-0022](adr/0022-budget-windows.md)) |
| Grafana Cloud | Above free-tier limits | Cardinality budget and sampling in Alloy |
| Everything | When something is left running | AWS Budgets alarms and a nightly destroy job |
