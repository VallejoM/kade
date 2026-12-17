# ADR-0014: Tenant budgets are enforced in tokens; EUR is reported, not enforced

- Status: accepted. The windows (`tokensPerDay`, `externalTokensPerMonth`) and the global rate-limit service are replaced by [ADR-0022](0022-budget-windows.md); tokens enforced and EUR reported still hold.
- Deciders: Kade maintainers

## Context and problem statement

The first tenant schema had `budget.monthlyEUR`, described as a hard cap on external provider spend. [ADR-0003](0003-ai-gateway.md) already noted that agentgateway counts budgets in tokens, not currency. Nothing defined how EUR became tokens, `limits.tokensPerDay` was a second, overlapping limit, and `monthlyEUR: 0` could mean "blocked" or "unlimited". What unit does the tenant file promise, and what does the gateway enforce?

## Decision drivers

- The tenant file promises only what the gateway can enforce.
- G1: a tenant over budget gets 429 and an alert fires.
- No custom code in the request path.
- Cost per tenant stays visible in EUR, because that is what the budget is for.

## Considered options

1. Enforce tokens; report EUR from telemetry with a price table per alias
2. Keep EUR in the tenant file and convert to tokens in the tenant chart with a price per alias
3. Enforce EUR with a custom rate-limit service or an external processor that prices each response

## Decision outcome

Chosen option: **1, enforce tokens, report EUR**, because it is what agentgateway enforces today and it keeps the tenant file honest.

How agentgateway enforces it (checked in the [budget and spend limits docs](https://agentgateway.dev/docs/kubernetes/latest/documentation/llm/cost-controls/budget-limits/), v1.8, December 2026):

- An `AgentgatewayPolicy` with `traffic.rateLimit.global` and descriptors with `unit: Tokens` debits input plus output tokens per request. Cached input tokens count.
- Descriptors are CEL expressions, for example the tenant's API key metadata. The limits themselves live in the rate-limit server's configuration.
- Local rate limits can count tokens too, but they apply per gateway replica and their longest window is an hour. Daily and monthly token budgets need the global rate-limit service (#12).
- Correction (#11): this ADR first said that local rate limits count only requests, as the budget limits page says. The v1.8.1 API disagrees: `LocalRateLimit.tokens` is the "number of LLM tokens per unit of time", input plus output. The decision does not change; `limits.tokensPerMinute` is enforced locally by the tenant chart.
- Over the limit, the gateway answers 429.
- Correction: the schema also had `limits.maxConcurrentRequests`, which nothing enforced. agentgateway v1.8.1 has `maxConcurrentRequests` only for a whole gateway port (503 over the limit), not per route or per key. The field is removed. Fairness between tenants when the pool is saturated belongs with `spec.priority` and the endpoint picker in M3.

Schema:

| Field | Meaning | Enforced by |
| --- | --- | --- |
| `limits.tokensPerMinute`, `limits.tokensPerDay` | Throughput on all traffic, self-hosted included. Protects shared capacity from a noisy neighbour. | Gateway rate limits |
| `budget.externalTokensPerMonth` | Input plus output tokens per month to `kade-eu` and `kade-judge`, failover from `kade-default` included. `0` means no external traffic. There is no "unlimited" value. | Global rate limit, `unit: Tokens` |
| `budget.alertAtPercent` | Alert thresholds on the token budget | Alerts on gateway token metrics |

EUR per tenant is computed in telemetry from `gen_ai.client.token.usage` and a versioned price table per alias, and shown on the dashboard (#15). The initial numbers come from the old EUR values: for `shop` and `sre`, at the [list price of Mistral Medium 3.5](https://docs.mistral.ai/inference/pricing) (USD 1.50 input and 7.50 output per million tokens, about USD 3 per million at three input tokens per output token), rounded down. A cheaper EU model only makes them more conservative. For `evals`, the number is a placeholder until the judge model is chosen.

### Consequences

- Good: every field in the tenant file maps to a mechanism that exists.
- Good: `0` has one meaning, and the `load` tenant cannot reach a paid provider.
- Bad: the EUR cost of a token budget changes when a provider changes its prices or the alias moves to another model. The price table and the dashboard make that visible; the budget does not follow it automatically.
- Bad: output tokens are only known after the response, so the request that crosses the limit is likely to complete and the next one gets 429. Overshoot is bounded by the tokens of requests in flight. The CI smoke test (#16) measures it.
- Bad: failover counts against the external budget. A tenant with no budget left gets 429 during a self-hosted outage instead of failing over. That is the intended cost control, and the `platform-tenant-budget-exhausted` scenario covers it.

### Confirmation

- The tenant chart (#11) renders `externalTokensPerMonth` into a global rate-limit descriptor, and the smoke test (#16) shows 429 for one tenant only once its budget is used.
- Invalid fixtures in `tests/schemas/invalid/tenant/` reject a budget in EUR and a negative budget.

### If this turns out to be wrong

If the chosen rate-limit server has no monthly window, render the monthly budget as a daily one (`externalTokensPerMonth / 30`) and keep the schema unchanged. If token budgets prove too coarse for cost control, add EUR enforcement as option 3 behind a new ADR; the tenant schema would gain an optional EUR field without removing the token one.

## Pros and cons of the options

### Tokens enforced, EUR reported

- Good: native in agentgateway; no code in the request path.
- Bad: the budget is not in the unit people think in.

### EUR in the file, converted in the chart

- Good: the tenant owner writes EUR.
- Bad: the conversion uses a price that changes outside Git, and with failover one alias can reach several prices. The file would still promise a cap the gateway does not keep.

### EUR enforced by a custom service

- Good: exact unit.
- Bad: custom code in the request path for every model call, against the principle of reusing before building; one maintainer would own its availability.

## More information

- [agentgateway budget and spend limits](https://agentgateway.dev/docs/kubernetes/latest/documentation/llm/cost-controls/budget-limits/)
- [envoyproxy/ratelimit](https://github.com/envoyproxy/ratelimit), a global rate-limit service with `month` units
- [ADR-0003](0003-ai-gateway.md), [ADR-0005](0005-default-model.md)
