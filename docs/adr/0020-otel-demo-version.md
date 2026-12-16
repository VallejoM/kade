# ADR-0020: OpenTelemetry Demo 3.2.0 for the shop tenant; AI faults from the agent's flags

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

[ADR-0006](0006-workloads.md) chose "the OpenTelemetry Demo 3.x" and, in the same text, its product-reviews service and mock LLM with the `llmInaccurateResponse` and `llmRateLimitError` flags. Those two do not coexist: 3.0.0 removed `product-reviews` and the LLM service and added an agent, an MCP server and a chatbot. 3.1.0 added two AI flags to the agent: `aiSlowResponse` and `aiRunawayAgent`. The scenario catalogue, the `product-reviews` value in the label schema and the M2 exit criteria assume both. Which version is the shop tenant, and which AI faults does it give?

## Decision drivers

- Realistic AI traffic through the gateway: an agent with tools, not a single summarisation call.
- Labelled AI faults available as feature flags.
- A maintained version; Renovate keeps it current.
- The traffic must reach Kade's gateway: an OpenAI-compatible base URL and model name.

## Considered options

1. Demo 3.2.0 (Helm chart `opentelemetry-demo` 0.43.1): agent, MCP and chatbot; faults from `aiSlowResponse` and `aiRunawayAgent`
2. Demo 2.2.0: product-reviews and the mock LLM with `llmInaccurateResponse` and `llmRateLimitError`
3. Demo 3.2.0 plus product-reviews copied from 2.2.0

## Decision outcome

Chosen option: **Demo 3.2.0**, because it is the maintained line, its LangGraph agent with MCP tools is the traffic an AI platform actually serves, and its two AI flags map onto platform faults Kade already measures.

- The agent reads `LLM_BASE_URL`, `LLM_MODEL` and `API_KEY`. Kade points them at `/tenants/shop/v1` with model `kade-default` and the shop key. `USE_VCR` (recorded LLM answers, on by default in the demo) is turned off.
- Scenario changes:

| Old scenario | New scenario | Flag | Fault seen by the platform | Expected component | Cause class |
| --- | --- | --- | --- | --- | --- |
| `shop-llm-rate-limit` | `shop-agent-runaway` | `aiRunawayAgent` | The agent loops over a tool and burns the shop tenant's tokens; the gateway answers 429 to shop only | `shop-agent` | `runaway_agent` |
| `shop-llm-inaccurate-response` | `shop-agent-slow-llm-client` | `aiSlowResponse` | Agent spans get 5 or 10 s slower; gateway and model spans do not. A good trap: the cause is in the client, not the model | `shop-agent` | `application_latency` |

- The quality-regression scenario (wrong answers with no error) has no flag in 3.x. It moves to the platform: `platform-bad-route-config` can point `kade-default` at a weaker model, and the online quality check detects it.
- New `component` and `cause_class` values go into the label schema with the scenarios that use them, in M2, as [ADR-0013](0013-machine-checkable-labels.md) requires. `product-reviews` and `shop-llm` are removed then.

### Consequences

- Good: shop traffic is agentic (tool calls, MCP), which exercises the gateway, budgets and traces better than one summarisation call.
- Good: `aiRunawayAgent` turns a demo flag into a platform incident: budget exhaustion caused by an agent bug.
- Bad: `aiRunawayAgent` works by adding an instruction to the system prompt. A small model, or the simulator in local mode, may ignore it. The scenario needs a model that follows tool-use instructions; check with `kade-default` in M3 and with `kade-eu` before.
- Bad: no built-in quality-regression flag.
- Bad: the agent instruments with the Traceloop SDK. It exports plain OTLP and the demo's collector maps it to `gen_ai.*`; Kade's Alloy pipeline must keep that mapping. Kade's rule against vendor SDKs applies to Kade's own code, not to reused workloads.

### Confirmation

M2 exit criteria: one chatbot conversation is one trace from the chatbot through the agent and MCP server to the gateway and the model; `aiRunawayAgent` produces 429 for shop only.

### If this turns out to be wrong

If the agent flags are too weak as faults, add option 3: copy product-reviews and the mock LLM from 2.2.0 as a separate workload. Cost: maintaining a fork of one service.

## Pros and cons of the options

### Demo 3.2.0

- Good: maintained; agentic traffic; two AI flags.
- Bad: no quality flag; runaway depends on the model.

### Demo 2.2.0

- Good: the product-reviews flags give a quality regression and a rate limit with no model dependency.
- Bad: frozen at an old release; no agent or MCP traffic; the rate-limit flag fakes a 429 inside the demo instead of hitting the real gateway budget.

### 3.2.0 plus product-reviews from 2.2.0

- Good: both sets of faults.
- Bad: a forked service to keep running against a newer demo.

## More information

- [OpenTelemetry Demo 3.1.0 release notes](https://github.com/open-telemetry/opentelemetry-demo/releases/tag/3.1.0) (agent flags; 3.0.0 removed product-reviews and the LLM service)
- [OpenTelemetry Demo feature flags](https://opentelemetry.io/docs/demo/feature-flags/)
- Chart `opentelemetry-demo` 0.43.1, `appVersion` 3.2.0, in [opentelemetry-helm-charts](https://github.com/open-telemetry/opentelemetry-helm-charts)
