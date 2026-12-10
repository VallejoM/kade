# Shop tenant: OpenTelemetry Demo

The product tenant. Runs the [OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo) 3.x, whose AI stack (a LangGraph agent, an MCP server, a chatbot and an LLM-backed product-review service) calls models through Kade's gateway ([ADR-0006](../../docs/adr/0006-workloads.md)).

- Milestone: M2
- Reuses: the demo's Helm chart, services and flagd feature flags
- Builds: Helm values only

## Configuration to provide

- LLM base URL pointing at the gateway, with the `shop` tenant key from an external secret.
- Model alias `kade-default`.
- Recorded-response mode turned off for the agent, so traffic is real.
- The demo's mock LLM kept as an extra backend, to use its failure flags (`llmRateLimitError`, `llmInaccurateResponse`).
- Telemetry exported to Alloy, keeping the demo's normalisation to official `gen_ai.*` attributes.
- Resource requests sized for kind; documented minimums.

## Done when

A shopper conversation in the chatbot produces one trace across the chatbot, the agent, the MCP server, the gateway and the model server, with tokens and cost per feature visible in Grafana.
