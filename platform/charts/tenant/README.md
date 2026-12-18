# Tenant chart

Turns one tenant file from [`tenants/`](../../../tenants/README.md) into everything a tenant needs. This is the "platform as a product" layer: onboarding is a pull request.

- Milestone: M1 (v0), M6 (v1)
- Reuses: agentgateway policy resources, an Argo CD ApplicationSet, External Secrets (cloud, M3), Grafana alerting and dashboards as code
- Builds: the chart itself

## How it is deployed

The `tenants` ApplicationSet ([`root/templates/apps/tenants.yaml`](../../gitops/root/templates/apps/tenants.yaml)) creates one Application, `tenant-<name>`, for every `tenants/*.yaml`. Each Application renders this chart with the tenant file as a values file. Deleting the file deletes the Application and everything it rendered. The file name must match `metadata.name`; `just render-tenants` checks it.

Where each resource lives, and why ([ADR-0015](../../../docs/adr/0015-tenant-routes-in-platform-namespace.md)):

| Namespace | Resources | Owner |
| --- | --- | --- |
| `tenant-<name>` | Namespace, NetworkPolicies, the workload's key (`gateway-key`) | The tenant runs workloads here |
| `kade-gateway` | HTTPRoute `tenant-<name>`, AgentgatewayPolicy `tenant-<name>`, the gateway's copy of the key (`tenant-<name>-key`) | Platform only. A tenant cannot edit its own limits |

## Renders

| Resource | From tenant field | Milestone |
| --- | --- | --- |
| Namespace `tenant-<name>`, label `kade.vallejom.github.io/tenant`, Pod Security `restricted` | `metadata.name` | M1 |
| NetworkPolicies: deny all; then traffic between pods of the tenant, egress to DNS, the gateway proxy and OTLP in `kade-observability` (4317, 4318), and ingress from `kade-observability` for scrapes. No egress to the internet, to the model servers or to other tenants | always | M1 |
| HTTPRoute with two rules: `POST /tenants/<name>/v1/chat/completions` to the `kade-default` AI backend, `GET /tenants/<name>/v1/models` to the InferencePool. Anything else is 404 | `metadata.name` | M1 |
| API key authentication against the tenant's key | `metadata.name` | M1 |
| Model allowlist: a POST whose `model` is not listed gets 403 | `spec.models.allowed` | M1 |
| Token rate limits per minute and per hour, input plus output tokens: 429 when either is exceeded | `spec.limits.tokensPerMinute`, `spec.limits.tokensPerHour` | M1 |
| Hourly limit on external provider tokens; no external route for `0` | `spec.budget.externalTokensPerHour` | M3, with external routing (#10) |
| Default model route | `spec.models.default` | Not rendered in v0; clients send `model` |
| Gateway key as an external secret | `metadata.name` | M3 (local mode uses `just tenant-keys`) |
| Request priority in the inference pool | `spec.priority` | M3 |
| MCP server and tool allowlist | `spec.mcp` | M4 |
| Content capture setting in the telemetry pipeline | `spec.telemetry.captureContent` | M2 |
| Budget alerts at the configured thresholds | `spec.budget.alertAtPercent` | M6 |
| SLO and burn-rate alerts | `spec.slo` | M6 |
| Tenant dashboard | always | M6 |

## Why the AI backend

A route straight to an InferencePool is plain HTTP for agentgateway: it picks the endpoint but does not parse the LLM API. It reads no token usage, so a token rate limit never fires, and it emits no `gen_ai.*` telemetry. Chat completions therefore go to the `AgentgatewayBackend` `kade-default` in `kade-inference` (`ai.provider.custom` with the pool as `backendRef`), which still asks the endpoint picker for the pod. That backend has no models format, so `GET /models` goes to the pool directly. Tested in kind: 429 after the limit with the AI backend, never without it.

## Validation

The chart carries `values.schema.json`, a generated copy of [`tenants/schema/tenant.schema.json`](../../../tenants/schema/tenant.schema.json) without the top-level `additionalProperties: false`, so that the chart's own values pass. Helm validates every render against it, so Argo CD refuses an invalid tenant file even if one reached `main`; CI already rejects it earlier. Helm cannot follow a `$ref` outside the chart, hence the copy. After changing the tenant schema, run `python tests/schemas/check_chart_schema.py --write`; a pre-commit hook fails when the copy is stale.

## Keys

Keys never come from Git. `just tenant-keys` (run by `just up`) does this for every namespace labelled `kade.vallejom.github.io/tenant`:

1. Reads `KADE_TENANT_KEY_<NAME>` from `.env`, or generates a random key and appends it.
2. Writes the key to `kade-gateway/tenant-<name>-key` as `{"key": ..., "metadata": {"tenant": "<name>"}}`, the format agentgateway reads. The metadata is available to policies as `apiKey.tenant`.
3. Writes the raw key to `tenant-<name>/gateway-key` (key `api-key`) for the workload.
4. Deletes gateway keys whose tenant namespace no longer exists.

Until the keys exist, the tenant's route rejects every request with 401: a policy whose key Secret is missing stays attached as `PartiallyValid` and fails closed (tested in kind). Rotate a key by changing or deleting its line in `.env` and running `just tenant-keys` again.

## Trying it

```bash
kubectl port-forward -n kade-gateway svc/kade 8080:80
KEY=$(sed -n 's/^KADE_TENANT_KEY_SHOP=//p' .env)
curl -s localhost:8080/tenants/shop/v1/chat/completions \
  -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"model": "kade-default", "messages": [{"role": "user", "content": "hello"}]}'
```

| Request | Expected |
| --- | --- |
| No key, or another tenant's key | 401 |
| `"model": "kade-judge"` as `shop` | 403 |
| More tokens than `tokensPerMinute` in a minute | 429 on the requests after the one that crossed the limit |
| Any other path or method, for example `PUT .../chat/completions` or `/v1/chat/completions` without the tenant prefix | 404 |
| `"stream": true` without `stream_options` | 200, and the last chunk carries `usage`: the gateway adds `include_usage` so streamed tokens count toward the limit |

`just smoke` sends all of these, and CI runs it after `just up` ([`tests/smoke/gateway.sh`](../../../tests/smoke/gateway.sh)).

## Limits of v0

- The rate limits are local: the counters live in the gateway pod. A restart or a new cluster refills them, and two replicas would allow twice the limit. v1 runs one replica and has no daily or monthly window ([ADR-0022](../../../docs/adr/0022-budget-windows.md)).
- Token counts are known only after the response, so the request that crosses the limit completes and the next one gets 429.
- A streamed request is charged from its final `usage` chunk. If the client disconnects before that chunk, the request is not charged. Tested in kind: with streams cut after one second, the tenant reached 429 after 192 requests instead of 104, and about half of the cut streams were never charged. agentgateway v1.8.1 can charge input tokens at admission (`tokenize`), but only in its standalone config, not through the Kubernetes API.
- Admission only checks that the bucket is not empty, and each bucket refills all at once at the end of its interval (a minute or an hour). Requests in flight when it empties are served in full, and a burst across a refill can pass up to about twice that window's limit.
- `kade-eu` passes the allowlist but has no backend until #10: the route sends every chat completion to the `kade-default` backend, whatever the `model`.
- A tenant added to a running cluster needs `just tenant-keys` after Argo CD creates its namespace. In the cloud, External Secrets (M3) removes that step.

## Done when

Adding a valid file to `tenants/` and merging it creates all of the above with no manual steps, and removing the file removes them.
