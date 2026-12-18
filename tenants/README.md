# Tenants

One file per tenant. Adding a tenant is a pull request; merging it lets Argo CD render the [tenant chart](../platform/charts/tenant/README.md). Files are validated against [`schema/tenant.schema.json`](schema/tenant.schema.json) in pre-commit and CI.

| Tenant | Workload | Priority |
| --- | --- | --- |
| [`shop`](shop.yaml) | OpenTelemetry Demo: chatbot and agent | interactive |
| [`sre`](sre.yaml) | `triage-agent` and HolmesGPT | interactive |
| [`evals`](evals.yaml) | Eval harness and LLM judge | batch |
| [`load`](load.yaml) | GuideLLM synthetic traffic | batch |

## Format

```yaml
apiVersion: kade/v1alpha1
kind: Tenant
metadata:
  name: example              # namespace becomes tenant-example
spec:
  owner: example-team
  purpose: What the tenant uses AI for
  priority: interactive      # interactive | batch
  models:
    allowed: [kade-default, kade-eu]
    default: kade-default
  limits:
    tokensPerMinute: 60000
    tokensPerHour: 1000000
  budget:
    externalTokensPerHour: 200000  # 0 blocks external models, from M3 (#10)
    alertAtPercent: [50, 80, 100]
  mcp:
    allowedServers: [shop]   # grafana | tempo | kubernetes | knowledge | shop
  telemetry:
    captureContent: false    # keep prompts and completions in telemetry
  slo:
    availabilityPercent: 99.5
    ttftP95Seconds: 2
```

## Calling the gateway

Each tenant has its own route and key ([tenant chart](../platform/charts/tenant/README.md)). From an OpenAI-compatible client:

| Setting | Value |
| --- | --- |
| Base URL | `http://kade.kade-gateway.svc.cluster.local/tenants/<name>/v1` |
| API key | Secret `gateway-key`, key `api-key`, in `tenant-<name>`. Locally, also `KADE_TENANT_KEY_<NAME>` in `.env` |
| Model | One of `models.allowed`; others get 403 |

## Limits and budget

- `limits` cap throughput on all of the tenant's traffic, self-hosted included, to protect shared capacity. The gateway enforces both windows; its counters live in the gateway pod, so they start again with every cluster ([ADR-0022](../docs/adr/0022-budget-windows.md)).
- `budget.externalTokensPerHour` caps input plus output tokens per hour to external providers (`kade-eu`, `kade-judge`), failover included. `0` blocks external models. It is rendered with external routing (#10). The gateway counts tokens, not money, so cost in EUR is reported on the dashboard ([ADR-0014](../docs/adr/0014-tenant-budgets-in-tokens.md)). The monthly money cap is the spending limit set at each provider, not a tenant field ([ADR-0022](../docs/adr/0022-budget-windows.md)).
- `models.default` must be one of `models.allowed`.
- Not enforced yet, though the schema accepts them: `priority` (M3), `budget.externalTokensPerHour` (M3, #10), `telemetry` (M2), `mcp` (M4), `budget.alertAtPercent` and `slo` (M6), and `models.default` (clients send `model`). Each field's `description` in the schema says so, and the [tenant chart](../platform/charts/tenant/README.md#renders) lists what it renders.

## Placeholder workloads

Until their real workloads arrive (GuideLLM for `load` in M3, `triage-agent` for `sre` in M4), `load` and `sre` each run a `placeholder` Deployment ([`platform/gitops/components/tenant-placeholders`](../platform/gitops/components/tenant-placeholders)). It sends one small chat completion to the gateway every 30 seconds with the tenant's own key, read from the `gateway-key` Secret, and logs the status code. `just smoke` checks that both get 200.

## Model aliases

Tenants never name a concrete model. The gateway exposes logical names, so the model behind them can change without touching tenants ([ADR-0005](../docs/adr/0005-default-model.md)).

| Alias | Backed by |
| --- | --- |
| `kade-default` | Self-hosted model in the inference pool, failing over to `kade-eu` |
| `kade-eu` | An EU-based provider's API |
| `kade-judge` | A frontier model, for evals only |
