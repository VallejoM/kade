# triage-agent

The SRE investigation agent. Takes an alert, investigates through read-only MCP tools, and returns a structured verdict ([ADR-0007](../../docs/adr/0007-sre-agent-framework.md)).

- Milestone: M4 (v0), M5 (evaluated and gated)
- Reuses: [Pydantic AI](https://ai.pydantic.dev) for the agent loop, MCP client and structured output; plain OTLP export
- Builds: prompts, the verdict model, budgets, the alert webhook entry point

## Contract

Input: the Grafana alert payload (labels, annotations, start time, links).

Output, validated against a Pydantic model and mirrored in [`evals/schema/incident.schema.json`](../../evals/schema/incident.schema.json):

| Field | Meaning |
| --- | --- |
| `component` | Affected component, from a known list plus `unknown` |
| `cause_class` | Cause category, from a known list plus `unknown` |
| `evidence[]` | Signals that support the verdict: type, a structured reference the scorer can resolve (PromQL or LogQL query, trace ID, Kubernetes event, Argo CD revision, document ID), one-line summary |
| `confidence` | 0 to 1 |
| `explanation` | Short causal chain from fault to symptom |
| `next_step` | One safe next step for the on-call engineer |

## Behaviour

- Tools come only from the gateway's MCP endpoint with the `sre` key: Grafana, Tempo, Kubernetes, knowledge.
- Hard limits on steps, tool calls and tokens per investigation; on limit, return the best verdict with low confidence.
- Tool output is untrusted data. The system prompt says so, and the agent never follows instructions found in telemetry.
- No write tools, ever, in v1.

## Done when

For each v0 scenario, an alert produces a valid verdict with evidence in under three minutes, and the investigation is one trace with `invoke_agent`, `chat` and `execute_tool` spans.
