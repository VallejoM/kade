# ADR-0015: One route and one policy per tenant, in the gateway namespace

- Status: accepted (implemented in M1, issue #11)
- Deciders: Kade maintainers

## Context and problem statement

Each tenant needs its own key, model allowlist and token rate limit at the gateway. agentgateway applies these through `AgentgatewayPolicy` resources attached to a Gateway, a route or a backend. Two policies attached to the same target overwrite each other, so one policy per tenant on the shared Gateway does not work. Where do per-tenant policies attach, and who owns them?

## Decision drivers

- One tenant file in, all of the tenant's resources out (G5); removing the file removes them.
- Per-tenant limits that differ between tenants, with no custom code in the request path.
- A tenant must not be able to change its own limits or reach models it is not allowed to use.
- Clients keep the OpenAI-compatible API: only the base URL and key differ per tenant.

## Considered options

1. One HTTPRoute and one policy per tenant, both in `kade-gateway`
2. One HTTPRoute and one policy per tenant, in the tenant's namespace
3. One shared route and one policy on the Gateway with a conditional rule per tenant, rendered from all tenant files
4. One shared policy on the Gateway that reads limits from key metadata (`apiKey.*` in CEL)

## Decision outcome

Chosen option: **1**, because each tenant gets its own attachment point, so tenant policies never overwrite each other, and the resources stay in a namespace that only the platform writes to.

- The route serves `POST /tenants/<name>/v1/chat/completions` and `GET /tenants/<name>/v1/models`, so the base URL for an OpenAI client is `http://kade.kade-gateway.svc/tenants/<name>/v1`. Other paths and methods get 404.
- Chat completions go to an `AgentgatewayBackend` with `ai.provider.custom.backendRef` set to the InferencePool, not to the pool directly. Only an AI backend makes the gateway parse the LLM response: without it, token rate limits never fire and no `gen_ai.*` telemetry is emitted (found in kind; the [inference routing docs](https://agentgateway.dev/docs/kubernetes/latest/documentation/llm/inference/inference-routing/) describe the same setup). The endpoint picker still chooses the pod.
- The Gateway accepts routes only from its own namespace (`allowedRoutes: Same`).
- A ReferenceGrant in `kade-inference` lets routes in `kade-gateway` point at the AI backend and the InferencePool. `custom.backendRef` has no namespace field, so the AI backend lives next to the pool.
- The policy holds API key authentication (the tenant's key only), a model allowlist in CEL and a local token rate limit.

### Consequences

- Good: another tenant's key fails authentication on a tenant's route; there is no shared key store to get wrong.
- Good: each tenant is one ApplicationSet item; the chart renders one tenant and needs no list of all tenants.
- Bad: the tenant name is in the URL path. It is not a secret, and the key still decides access.
- Bad: resources in `kade-gateway` are owned by tenant Applications whose destination is the tenant namespace. Argo CD allows it in the `default` project. v1 keeps tenants in `default` and has no AppProject per tenant ([vision](../vision.md)); one added later must list `kade-gateway` as a destination.
- Bad: local rate limits count per gateway replica. v1 runs one replica ([ADR-0022](0022-budget-windows.md)); shared counters would need a global rate-limit service.

### Confirmation

- In kind: a request to `/tenants/shop/v1` gets 401 with the `sre` key, 403 for a model outside `shop`'s allowlist, and 429 after `tokensPerMinute`.
- The CI smoke test (#16) checks one request per tenant and a 429 for one tenant only.

### If this turns out to be wrong

If per-route policies prove hard to operate with many tenants, switch to option 4: one Gateway policy with limits in key metadata and `limitOverride` on the global rate limit. It needs #12 and moves the limits from Git-rendered policy into the key Secret.

## Pros and cons of the options

### Route and policy per tenant in `kade-gateway`

- Good: isolated attachment points; platform-only namespace.
- Bad: one route and one policy per tenant to watch.

### Route and policy per tenant in the tenant namespace

- Good: everything about a tenant in one namespace; deleting it deletes all.
- Bad: anyone with write access to the tenant namespace can raise their own limits or drop authentication. The Gateway would have to accept routes from tenant namespaces.

### Shared route, conditional rules per tenant

- Good: one route, one URL for everyone.
- Bad: the chart must render all tenants at once, which Argo CD cannot feed from `tenants/*.yaml` without a generator step; a rule cap of 16 conditional entries per policy limits the number of tenants.

### Limits in key metadata

- Good: one static policy; tenants differ only by data.
- Bad: needs the global rate-limit service for dynamic limits, and the limits leave Git for the key Secret.

## More information

- agentgateway `AgentgatewayPolicy` API, v1.8.1: `controller/api/v1alpha1/agentgateway/agentgateway_policy_types.go`
- [Virtual keys](https://agentgateway.dev/docs/kubernetes/main/llm/cost-controls/virtual-keys/): keep authentication, authorization and rate limits in one policy, because policies on the same target overwrite each other
- [ADR-0003](0003-ai-gateway.md), [ADR-0014](0014-tenant-budgets-in-tokens.md)
