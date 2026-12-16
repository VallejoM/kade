# Shop tenant: OpenTelemetry Demo

The product tenant. Runs the [OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo) 3.2.0, whose AI stack (a LangGraph agent, an MCP server and a chatbot) calls models through Kade's gateway ([ADR-0006](../../docs/adr/0006-workloads.md), [ADR-0020](../../docs/adr/0020-otel-demo-version.md)).

- Milestone: M2
- Reuses: the demo's Helm chart, services and flagd feature flags
- Builds: Helm values only

## Configuration to provide

- LLM base URL pointing at the gateway, with the `shop` tenant key from an external secret.
- Model alias `kade-default`.
- Recorded-response mode (`USE_VCR`) turned off for the agent, so traffic is real.
- The agent's AI flags, `aiRunawayAgent` and `aiSlowResponse`, available in flagd for the shop scenarios.
- Telemetry exported to Alloy, keeping the demo's normalisation to official `gen_ai.*` attributes.
- Resource requests sized for kind; documented minimums.

## Done when

A shopper conversation in the chatbot produces one trace across the chatbot, the agent, the MCP server, the gateway and the model server, with tokens and cost per feature visible in Grafana.
