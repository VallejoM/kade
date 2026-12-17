# ADR-0009: OpenTelemetry GenAI conventions, Alloy pipeline, Grafana Cloud backend

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

Kade must trace requests from an agent or a chat message to the model server and the GPU, attribute everything to a tenant, and keep it affordable. Which conventions, pipeline and backend?

## Decision drivers

- Standard, vendor-neutral telemetry.
- One pipeline for tenant attribution, filtering, sampling and redaction.
- Zero backend operations for one maintainer, on a free tier.
- Ability to prove backend portability.

## Considered options

1. OpenTelemetry GenAI conventions, Grafana Alloy, Grafana Cloud
2. OpenInference conventions with Arize Phoenix
3. Langfuse as the primary backend
4. Self-hosted LGTM stack
5. Upstream OpenTelemetry Collector instead of Alloy

## Decision outcome

Chosen option: **OpenTelemetry GenAI semantic conventions, Grafana Alloy (k8s-monitoring chart) and Grafana Cloud**.

- The GenAI conventions are the neutral standard; they moved to [their own repository](https://github.com/open-telemetry/semantic-conventions-genai) in June 2026 and remain in Development, so Kade pins a commit and documents each component's emitted generation.
- Alloy is an OpenTelemetry Collector distribution the maintainer runs in production; the k8s-monitoring chart covers cluster telemetry with little configuration.
- Grafana Cloud's free tier covers traces, metrics and logs, and includes Agent Observability.
- Amendment (M1 gap review, 17 December 2026): the audit trail of AI usage is the gateway's spans, not a separate log. The gateway traces every request, including those whose `traceparent` has the sampled flag off, and gateway spans are exempt from any sampling in Alloy. Pod logs stay off; the access log carries the tenant for `kubectl logs` ([observability](../observability.md#trace-model)).

### Consequences

- Good: workloads only speak OTLP; backends are interchangeable.
- Bad: the free tier forces a cardinality budget and sampling (see [observability.md](../observability.md#cardinality-and-volume-budget)).
- Bad: the choice reflects the maintainer's Grafana focus; mitigated by an optional second OTLP backend (for example Langfuse) in "Later" to prove portability.

### Confirmation

One investigation produces one trace across agent, gateway, MCP servers and vLLM in Grafana Cloud, with `kade.tenant.id` on every span.

### If this turns out to be wrong

Replace the exporter in Alloy; no workload changes. If Alloy blocks a needed processor, swap in the upstream Collector with the same configuration concepts.

## More information

- [observability.md](../observability.md)
- [k8s-monitoring Helm chart](https://github.com/grafana/k8s-monitoring-helm)
