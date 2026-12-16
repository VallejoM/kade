# ADR-0006: OpenTelemetry Demo as the product tenant; own SRE agent plus HolmesGPT as baseline

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

A platform with no realistic workload proves nothing. Kade needs tenants that generate believable AI traffic, applications that can break in labelled ways, and an agent that investigates. Which workloads?

## Decision drivers

- Realism: user-facing AI features, agents with tools, microservices that fail.
- Reuse: no custom demo application.
- Ground truth: failures that can be switched on and labelled.
- Framework diversity: a platform must serve agents built with different frameworks.
- Visibility in the OpenTelemetry and CNCF communities.

## Considered options

1. OpenTelemetry Demo as the product tenant; `triage-agent` plus HolmesGPT as the SRE tenant
2. A custom demo application
3. HolmesGPT only, no own agent
4. Own agent only, no baseline
5. A game as the workload (an earlier idea)

## Decision outcome

Chosen option: **the OpenTelemetry Demo 3.x as the `shop` tenant, `triage-agent` and HolmesGPT as the `sre` tenant**, with the eval harness and GuideLLM as batch tenants.

- The OpenTelemetry Demo 3.0 added [a LangGraph ReAct agent, an MCP server and a chatbot](https://opentelemetry.io/blog/2026/we-broke-the-demo/), fully instrumented, next to a product-reviews service that calls an OpenAI-compatible LLM. Its mock LLM supports failure flags such as `llmInaccurateResponse` and `llmRateLimitError` ([pull request](https://github.com/open-telemetry/opentelemetry-demo/pull/2663)), and the rest of the demo has flagd feature flags for service failures. That is realistic AI traffic and labelled failures for free.
- [HolmesGPT](https://www.cncf.io/blog/2026/01/07/holmesgpt-agentic-troubleshooting-built-for-the-cloud-native-era/) is a CNCF Sandbox AI SRE agent that works with any LLM provider, MCP servers and runbooks. It is the external baseline that keeps Kade's evals honest.
- `triage-agent` is built anyway because learning agent design is a project goal and the evals need a subject the maintainer controls ([ADR-0007](0007-sre-agent-framework.md)).
- The platform then serves agents from three frameworks (LangGraph, Pydantic AI, HolmesGPT's own loop), which is the real situation an AI platform team faces.

### Consequences

- Good: credible traffic, credible failures, and a community everyone in observability recognises.
- Good: comparisons with HolmesGPT answer "why not just use the existing tool?" with data.
- Bad: the demo is resource-heavy; it may not fit a small laptop and can run on cloud CPU nodes instead.
- Bad: the demo changes between major versions (3.0 renamed attributes); pin the chart version.

### Confirmation

M2 exit criteria: one shopper conversation is one trace across at least four services and the gateway. M5: the baseline comparison appears in the eval report.

### If this turns out to be wrong

If the demo is too heavy or unstable, keep only its agent, MCP and product-reviews services. If `triage-agent` overruns its hours budget, drop it and evaluate HolmesGPT alone; the platform and the eval method survive unchanged.

## More information

- The demo version and its AI faults are decided in [ADR-0020](0020-otel-demo-version.md) (proposed): 3.x has no product-reviews service or mock LLM.

- [OpenTelemetry Demo agent service](https://opentelemetry.io/docs/demo/services/agent/)
- [OpenTelemetry Demo product reviews service](https://github.com/open-telemetry/opentelemetry-demo/tree/2.2.0/src/product-reviews) (Demo 2.2.0; not in 3.x)
- [HolmesGPT](https://github.com/robusta-dev/holmesgpt)
