# ADR-0016: Route by model name with AgentgatewayModel, failover as a virtual model

- Status: proposed
- Deciders: Kade maintainers

## Context and problem statement

Tenants call one OpenAI-compatible endpoint and choose a model alias in the body: `kade-default`, `kade-eu` or `kade-judge`. Today every `chat/completions` request goes to the `kade-default` backend, the InferencePool. The tenant policy checks the alias against the tenant's allowlist, so a request for `kade-eu` passes the check and is then served by the local pool. Issue #10 also asks that `kade-default` fails over to the EU provider when the pool has no healthy endpoint. How does the gateway pick a provider from the model name in the body?

## Decision drivers

- The model is in the request body. Gateway API route matching only sees the path and headers.
- One endpoint per tenant, OpenAI compatible: clients change the model name, not the URL.
- Failover from `kade-default` to `kade-eu` without client changes.
- Tokens to external providers must be countable apart from local tokens: `budget.externalTokensPerHour` ([ADR-0014](0014-tenant-budgets-in-tokens.md), [ADR-0022](0022-budget-windows.md)).
- No new component unless the gateway cannot do it.

## Considered options

1. agentgateway `AgentgatewayModel`: one concrete model per alias, and `kade-default` as a virtual model with failover
2. Body-Based Router (BBR) of the Gateway API Inference Extension, plus one HTTPRoute rule per model header
3. `AgentgatewayBackend` with priority groups
4. One path per model (`/tenants/<n>/v1/eu/chat/completions`)

## Decision outcome

Chosen option: **`AgentgatewayModel`**, because the gateway already reads the model from the body, it is the only option that does model routing and failover in one place, and it adds no component.

Shape, to be confirmed in #10:

| Resource | Spec |
| --- | --- |
| `kade-pool` (concrete, internal) | `provider: Custom`, `custom.backendRef` to the InferencePool |
| `kade-eu-provider` (concrete, internal) | The EU provider, key from a Secret created from `.env` |
| `kade-default` (virtual, public) | `failover`: `kade-pool` at priority 0, `kade-eu-provider` at priority 1 |
| `kade-eu` (virtual, public) | One target: `kade-eu-provider` |

The tenant HTTPRoute rule for `chat/completions` sends to the `AgentgatewayModel` backend `*`, and the tenant policy keeps the allowlist on `llm.originalModel`, the name the client asked for. External tokens are counted with a rate-limit key on `llm.provider`.

### Consequences

- Good: no BBR ext-proc to run, pin and observe.
- Good: `kade-default` failover and `kade-eu` share one provider definition and one key.
- Bad: `AgentgatewayModel` is `v1alpha1` and may change between agentgateway releases; Renovate updates must be read, not merged blind. The CRD ships in the v1.8.1 CRD chart and the controller watches it; an upstream example still mentions a Helm value `agentgatewayModels.enabled`, which the v1.8.1 chart values do not have. Check in #10.
- Bad: models and their targets must live in the same namespace as the route they attach to. With routes in `kade-gateway` ([ADR-0015](0015-tenant-routes-in-platform-namespace.md)), the models live there too, and the pool reference crosses into `kade-inference` (a ReferenceGrant, as today).
- Bad: an `AgentgatewayPolicy` cannot target an `AgentgatewayModel`; per-model settings go in the model's inline `policies`.
- Open: failover picks the next priority only when every target at the current one is degraded. With the pool at zero replicas and EPP flow control holding requests ([ADR-0017](0017-scale-from-zero.md)), the first requests wait instead of failing over. Whether a cold start should wait or fail over is measured in the M3 spike.

### Confirmation

Issue #10: a request for `kade-eu` is answered by the provider; with the simulators at zero, `kade-default` is answered by the provider; gateway spans show `gen_ai.provider.name` and the original model; the external token counter moves only for provider traffic.

### If this turns out to be wrong

Switch to option 2. BBR copies the model into a header, and the tenant HTTPRoute matches the header to one backend per model. Failover then moves to `AgentgatewayBackend` priority groups (option 3) on the `kade-default` backend. Cost: one more Deployment and ext-proc hop, and the route template grows by one rule per model.

## Pros and cons of the options

### AgentgatewayModel

- Good: model routing, virtual models (failover, weighted, conditional) and the provider list in one API.
- Good: `llm.originalModel` keeps the alias for policies and telemetry after the rewrite.
- Bad: alpha API.

### Body-Based Router

- Good: part of the Gateway API Inference Extension, works with any conformant gateway.
- Bad: one more component, one more hop, and failover still needs something else.

### AgentgatewayBackend priority groups

- Good: stable API, already used for `kade-default`.
- Bad: failover only. All providers in a backend serve whatever model the client sends; it does not route `kade-eu` and `kade-default` to different places.

### One path per model

- Good: works today with no new API.
- Bad: not OpenAI compatible. Every client (OpenTelemetry Demo agent, HolmesGPT, Pydantic AI) would need a base URL per model.

## More information

- [agentgateway models](https://agentgateway.dev/docs/kubernetes/latest/llm/models/about/) and [virtual models](https://agentgateway.dev/docs/kubernetes/latest/llm/models/virtual/)
- `AgentgatewayModel` types in agentgateway v1.8.1: `controller/api/v1alpha1/agentgateway/agentgateway_model_types.go`
- [Gateway API Inference Extension](https://github.com/kubernetes-sigs/gateway-api-inference-extension) (Body-Based Router under `pkg/bbr`)
