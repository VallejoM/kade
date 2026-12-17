# ADR-0003: agentgateway as the single gateway for LLM, MCP and inference traffic

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

Every model call and every tool call from a tenant must pass through one point that knows the tenant, enforces limits and budgets, routes between self-hosted and external models, and emits telemetry. Which gateway?

## Decision drivers

- One data plane for three kinds of traffic: LLM APIs, MCP tools and self-hosted inference.
- Kubernetes Gateway API native, and conformant with the Gateway API Inference Extension.
- OpenTelemetry output with `gen_ai.*` attributes.
- Per-tenant keys, token rate limits and token budgets.
- Supply-chain posture.
- Adoption by teams that run AI platforms in production.

## Considered options

1. agentgateway
2. LiteLLM proxy
3. Envoy AI Gateway
4. kgateway with the Envoy data plane
5. A gateway written for Kade

## Decision outcome

Chosen option: **agentgateway**, because it is the only option that covers all three traffic types in one data plane and is a [conformant Inference Extension implementation](https://gateway-api-inference-extension.sigs.k8s.io/implementations/gateways/), while also emitting [`gen_ai.*` telemetry](https://agentgateway.dev/docs/standalone/main/llm/observability/) and supporting [token budgets per API key or user](https://agentgateway.dev/docs/kubernetes/1.5.x/documentation/llm/cost-controls/budget-limits/). It is a Linux Foundation project under Apache 2.0.

### Consequences

- Good: one place for identity, policy, routing and telemetry; MCP federation with per-tenant allowlists comes for free.
- Good: a security story for interviews: in 2026, LiteLLM's PyPI releases were compromised twice (1.82.7 and 1.82.8 in March, 1.107.0 in October); see [security.md](../security.md#supply-chain-lessons-applied).
- Bad: LiteLLM is more widely adopted. Mitigated by keeping every client on the OpenAI-compatible API, so the gateway is swappable, and by a comparison write-up in "Later".
- Bad: agentgateway moves fast (several major versions in a year); pin versions and read release notes before upgrades.
- Bad: budgets are counted in tokens, not currency, and local rate limits apply per gateway instance; use the global rate-limit service and compute cost in telemetry.

### Confirmation

- The agentgateway inference quickstart works in local mode with the simulator and the llm-d router.
- A tenant over budget receives 429 while other tenants are unaffected (CI smoke test).
- Gateway spans carry `gen_ai.operation.name`, request and response model, token usage and provider.

### If this turns out to be wrong

Switch the LLM path to the LiteLLM proxy (container image pinned by digest, not the PyPI package) and keep InferencePool routing through a conformant Gateway API implementation. MCP federation would then need a separate MCP gateway.

## What M1 changed

The decision holds. What running agentgateway v1.8.1 in M1 taught:

| Finding | Consequence |
| --- | --- |
| A route straight to an InferencePool is plain HTTP: no token usage is read, token limits never fire and no `gen_ai.*` telemetry is emitted | LLM routes go to an `AgentgatewayBackend` (`ai.provider.custom`) whose `backendRef` is the pool ([tenant chart](../../platform/charts/tenant/README.md#why-the-ai-backend)) |
| Local rate limits do count LLM tokens, contrary to the budget-limits docs page; their longest window is an hour | Tenant limits per minute and per hour; no global rate-limit service in v1 ([ADR-0014](0014-tenant-budgets-in-tokens.md), [ADR-0022](0022-budget-windows.md)). This replaces the last "Bad" above |
| With `stream: true` the gateway forces `include_usage`; a client that disconnects before the usage chunk is not charged for its output (about 47% of cut streams in kind) | Covered by the smoke test; upstream issue to be filed by the maintainer |
| `maxConcurrentRequests` exists only per gateway port | Removed from the tenant schema |
| Two `AgentgatewayPolicy` resources on the same target overwrite each other | One route and one policy per tenant ([ADR-0015](0015-tenant-routes-in-platform-namespace.md)) |
| Tracing, metrics and access log accept CEL attributes that see the API key's metadata; a client's unsampled `traceparent` switches off gateway spans unless `parentNotSampled` is set | Tenant on every span, metric and log line, and every request traced ([ADR-0009](0009-telemetry.md)) |

## Pros and cons of the options

### agentgateway

- Good: LLM, MCP, A2A and inference routing in one Rust data plane; Gateway API and Inference Extension conformance; OpenTelemetry built in.
- Bad: younger project, less common in job descriptions, fast-moving APIs.

### LiteLLM proxy

- Good: very widely used; rich provider coverage; virtual keys, budgets in currency and spend tracking.
- Bad: no Inference Extension support; MCP features are secondary; two supply-chain compromises in 2026.

### Envoy AI Gateway

- Good: Envoy-based, emits GenAI metrics following the OpenTelemetry conventions.
- Bad: separate stack from the MCP side; heavier to operate for one maintainer.

### kgateway

- Good: CNCF project; a dual control plane for Envoy and agentgateway.
- Bad: adds a layer on top of agentgateway without adding capabilities Kade needs.

### Custom gateway

- Good: maximum learning on the data path.
- Bad: reinvents a solved problem; out of scope by principle.

## More information

- [agentgateway](https://agentgateway.dev)
- [Inference routing with agentgateway](https://agentgateway.dev/docs/kubernetes/latest/inference/)
- [Kubernetes AI Gateway Working Group](https://kubernetes.io/blog/2026/03/09/announcing-ai-gateway-wg/)
