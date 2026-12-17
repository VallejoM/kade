# Observability

Kade is observed with OpenTelemetry from the agent to the GPU. The same telemetry feeds the dashboards, the alerts that start investigations, the tools the agent uses, and the eval scores. Decision: [ADR-0009](adr/0009-telemetry.md).

## Principles

1. **Native instrumentation first.** Use what agentgateway, vLLM, the Grafana MCP server, Pydantic AI and the OpenTelemetry Demo already emit. Add manual spans only where nothing exists.
2. **Standard names.** Follow the OpenTelemetry GenAI and MCP semantic conventions. Kade-specific attributes live under the `kade.` namespace.
3. **One pipeline.** Everything goes through Grafana Alloy, where tenant attribution, filtering, sampling and redaction happen.
4. **Backend-agnostic.** Nothing in the workloads depends on Grafana Cloud. Swapping or adding an OTLP backend is a pipeline change.

## Semantic conventions

The GenAI, provider-specific and MCP conventions moved out of the core repository into [open-telemetry/semantic-conventions-genai](https://github.com/open-telemetry/semantic-conventions-genai) with core release v1.42.0, and they are still in Development status. Consequences for Kade:

- Kade targets [v0.1.0](https://github.com/open-telemetry/semantic-conventions-genai/blob/v0.1.0/CHANGELOG.md) of that repository, pinned in [components.md](components.md). Names that Kade writes itself, such as `gen_ai.provider.name` values in incident labels, follow it.
- Where instrumentation supports it, set `OTEL_SEMCONV_STABILITY_OPT_IN=gen_ai_latest_experimental`.
- Maintain a compatibility table: which convention generation each component emits. Gaps found here become upstream issues.

| Component | Emits | Generation | Notes |
| --- | --- | --- | --- |
| agentgateway | Spans and metrics with `gen_ai.*` attributes (operation, request and response model, token usage, provider); access log on standard output | v1.8.1: core v1.40.0, before v0.1.0. Token usage is the `gen_ai.client.token.usage` histogram with `gen_ai.token.type`, which v0.1.0 replaced with `gen_ai.client.inference.operation.input_tokens` and `.output_tokens`; time to first token is `gen_ai.server.time_to_first_token`. Provider values match v0.1.0 (`mistral`) | `kade.tenant.id` on spans and in the access log and `kade_tenant_id` on metrics, from the API key's metadata (`frontend.tracing`, `frontend.accessLog` and `frontend.metrics` in the gateway's `tracing` policy). Every request is traced, including those whose `traceparent` asks not to be. An upgrade can rename these metrics: check the dashboard, the alert rules and the Alloy allowlist |
| vLLM | Server spans over OTLP; Prometheus metrics (`vllm:*`) | Not deployed yet | Enable with the OTLP traces endpoint flag |
| OpenTelemetry Demo agent and MCP | LangChain, OpenAI and MCP instrumentation; the demo normalises to official `gen_ai.*` | Not deployed yet | Keep the normalisation when routing through Alloy |
| Grafana MCP server | `tools/call <tool>` spans with `gen_ai.tool.name`, `mcp.method.name`, `mcp.session.id`; Prometheus metrics | Not deployed yet | OTLP over gRPC only |
| `triage-agent` (Pydantic AI) | `invoke_agent`, `chat`, `execute_tool` spans | Not built yet | Plain OTLP exporter, no vendor SDK |
| `knowledge-mcp` | MCP server spans, embeddings spans, database spans | Not built yet | Manual where needed |
| Eval harness | `gen_ai.evaluation.result` events and `kade.eval.*` metrics | Not built yet | Links each score to the investigation trace |

## Trace model

One investigation produces one trace:

```text
alert webhook (HTTP server)
  invoke_agent triage-agent                    kade.incident.id, kade.tenant.id=sre
    chat qwen                                  client span -> gateway span -> vLLM server span
    execute_tool query_prometheus              client span -> gateway MCP span -> Grafana MCP server span
    execute_tool traceql-search                ...
    execute_tool search_knowledge              ... -> knowledge-mcp -> embeddings + database spans
    chat qwen
  verdict posted (Grafana annotation)
```

One shopper conversation produces one trace from the chatbot through the demo's agent and MCP server to the gateway and the model server.

Context propagation: W3C Trace Context and Baggage over HTTP; the MCP `_meta` field where a transport has no headers.

## Kade attributes

| Attribute | Where | Meaning |
| --- | --- | --- |
| `kade.tenant.id` | Every span, metric and log from a tenant or about a tenant | Tenant that owns the request |
| `kade.incident.id` | Investigation spans, chaos spans | Links an investigation to its incident record |
| `kade.scenario.id` | Chaos and eval telemetry | Scenario that caused the incident |
| `kade.eval.run_id` | Eval telemetry | Groups scores from one eval run |

Tenant attribution: in M2, Alloy's Kubernetes attributes processor will map the namespace `tenant-<name>` to `kade.tenant.id` and overwrite any value a workload sets itself; today Alloy passes through what it receives. Gateway telemetry gets the tenant from the key: each key carries `{"tenant": "<name>"}` as metadata, and the gateway policy adds it to every span and metric with the CEL expression `apiKey.tenant`. Requests rejected before authentication (401) have no tenant: spans omit the attribute and metrics label it `unknown`.

Audit trail: the gateway's spans are the record of every model call (who, which model, how many tokens, what answer status), as `vision.md` and `security.md` promise. The gateway traces every request it receives, whatever the client's `traceparent` says, and Alloy must never sample gateway spans away. The access log on standard output carries the same tenant and trace ID for debugging with `kubectl logs`; it is not exported. CI checks both ([`tests/smoke/gateway.sh`](../tests/smoke/gateway.sh)).

## Metrics

| Source | Key metrics |
| --- | --- |
| Gateway | Requests, errors and latency by tenant, route and provider; token usage (`gen_ai.client.token.usage`); rate-limit and budget rejections |
| vLLM | `vllm:num_requests_running`, `vllm:num_requests_waiting`, `vllm:kv_cache_usage_perc`, `vllm:time_to_first_token_seconds`, `vllm:inter_token_latency_seconds`, preemptions, prefix-cache hits |
| GPU (DCGM) | Utilisation, framebuffer memory used, power, temperature |
| Autoscaling | KEDA scaler values and replicas; Karpenter node launches, disruptions and interruption events |
| MCP | Operation duration by tool and error type |
| Evals | Root-cause accuracy, evidence recall, time to verdict, cost per investigation, unsafe actions |

## Dashboards

All dashboards live in `dashboards/` as code. The grafana-operator delivers them and the alert rules to Grafana Cloud ([ADR-0021](adr/0021-grafana-content-as-code.md)); the resources are in `platform/gitops/components/grafana/`.

| Dashboard | For | Key panels |
| --- | --- | --- |
| Platform overview | Platform team | Traffic, errors and cost by tenant; budgets used; SLO status |
| Gateway and cost | Platform team, leadership | Tokens and cost per tenant, model and provider; failovers; 429s |
| Inference and GPU | Platform team | Queue, KV cache, TTFT, inter-token latency, GPU utilisation and memory, replicas, cost per hour |
| Investigations (war room) | SRE, demos | Traffic map, active investigation steps, time to verdict, verdict against label |
| Evals | Everyone | Accuracy over time, per scenario, per model and agent; cost per investigation |

## SLOs and alerts

| SLO | SLI | Target (lab) | Alert |
| --- | --- | --- | --- |
| Gateway availability for interactive tenants | Non-5xx responses / all responses | 99.5% | Multi-window burn rate |
| Interactive latency | TTFT p95 for `shop` and `sre` | Under 2 s | Burn rate on the threshold |
| Investigation completion | Investigations that end with a verdict | 95% | Burn rate |
| Budget | Tenant budget used | Under 100% | At 50, 80 and 100% |

Alerts that represent incidents (SLO burns, shop error rates) also call the investigation webhook.

Alert rules in place, all Grafana-managed. They fire and show in Grafana Alerting but notify no one yet: the first contact point is the investigation webhook in M4. No data counts as OK, because local clusters exist only while someone works.

| Rule | Fires when | For | Why |
| --- | --- | --- | --- |
| Tenant rate limited | A tenant got a `429` with reason `RateLimit` in the last 5 minutes | 0 s | G1's budget alert. The gateway's token limits are per minute and per hour ([ADR-0022](adr/0022-budget-windows.md)), and either one fires it. The 50 and 80% steps (`budget.alertAtPercent`) come with the tenant chart's alerts in M6 |
| Argo CD repo server down | `argocd-repo-server` has no available replica | 5 min | Without it Argo CD cannot render manifests, yet applications keep showing their last status, Synced included. Only an outside signal sees it |

## Pipeline responsibilities (Alloy)

- Receive OTLP from all workloads; scrape Prometheus endpoints of vLLM, DCGM, agentgateway, KEDA, Karpenter and kube-state-metrics.
- Add Kubernetes attributes and map namespaces to tenants.
- Drop metrics not on the allowlist (cardinality budget below).
- Tail sampling: keep all investigation traces, all error traces, slow traces and every gateway span; sample the rest.
- Remove prompt and completion content for tenants with content capture off.
- Export to Grafana Cloud. A second exporter can be added for portability tests.

## Cardinality and volume budget

The Grafana Cloud free tier allows 10,000 active metric series, 50 GB of logs and 50 GB of traces per month, with 14 days of retention ([pricing](https://grafana.com/pricing/)). Kade's budget:

| Source | Series budget | Control |
| --- | --- | --- |
| Kubernetes and node metrics | 3,000 | k8s-monitoring defaults with allowlist |
| vLLM and DCGM | 1,500 | Allowlist of the metrics above |
| Gateway, MCP, KEDA, Karpenter | 1,500 | Allowlist |
| OpenTelemetry Demo | 2,500 | Drop unused histograms |
| Evals and Kade metrics | 500 | Low-cardinality labels only |
| Headroom | 1,000 | |

The allowlist for scraped pods and Services is `annotationAutodiscovery.metricsTuning.includeMetrics` in `platform/gitops/components/observability/values.yaml`. A new component's metrics are dropped until they are added there. On 17 December 2026 it took the stack from 4,847 to 3,417 active series: the endpoint picker from 1,169 to 15, and CoreDNS (`kube-dns`) from 260 to its `up` series. A DNS scenario needs `coredns_*` added back.

Log and trace volume is controlled with tail sampling and by turning off content capture for load and batch tenants.

## Content capture policy

| Tenant | Prompts and completions in telemetry | Why |
| --- | --- | --- |
| `sre` | On | Needed to debug and evaluate the agent; no personal data involved |
| `shop` | Off by default, on for demos | Stands in for a product with user data |
| `evals` | On for failed cases only | Failure analysis |
| `load` | Off | Volume, no value |
