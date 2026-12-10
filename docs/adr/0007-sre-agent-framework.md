# ADR-0007: Build the SRE agent with Pydantic AI, not a hand-written loop

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

`triage-agent` takes an alert and returns a structured verdict after calling MCP tools. It must be small, typed, observable with OpenTelemetry, and easy to evaluate. Should the agent loop be written by hand or built on a framework, and which one?

## Decision drivers

- Learn agent design (tools, structured output, budgets, failure handling) without reinventing plumbing.
- Typed, validated verdicts.
- MCP client support.
- OpenTelemetry GenAI instrumentation built in, exported with plain OTLP.
- An evaluation library that fits the same code.
- Diversity on the platform: the shop tenant already uses LangGraph.

## Considered options

1. Pydantic AI with pydantic-evals
2. A hand-written loop over the OpenAI-compatible API
3. LangGraph
4. OpenAI Agents SDK
5. Strands Agents

## Decision outcome

Chosen option: **Pydantic AI**. The verdict is a Pydantic model, tools come from MCP servers through the gateway, the loop has explicit step and token limits, and telemetry goes out over plain OTLP without a vendor SDK. Pydantic AI has [full agent coverage in OpenTelemetry-based tooling](https://pydantic.dev/docs/logfire/integrations/agent-frameworks/support-matrix/) (model, tokens, cost, tools, messages), and [pydantic-evals](https://ai.pydantic.dev/evals/) provides datasets, custom evaluators and LLM judges for [ADR-0008](0008-evaluation-ground-truth.md).

### Consequences

- Good: little code to maintain; learning goes into prompts, tool design, budgets and evaluation.
- Good: two frameworks on the platform (LangGraph in the shop, Pydantic AI in SRE), plus HolmesGPT's own loop.
- Bad: framework abstractions hide some of the loop. Mitigation: document the loop by reading the agent's own spans, and keep the agent under a few hundred lines.

### Confirmation

The agent produces valid verdicts for the v0 scenarios, and its spans show `invoke_agent`, `chat` and `execute_tool` with correct parent-child relationships.

### If this turns out to be wrong

Switch to LangGraph (already present in the shop tenant) or drop the own agent and evaluate HolmesGPT only, per [ADR-0006](0006-workloads.md).

## More information

- [Pydantic AI](https://ai.pydantic.dev)
- [Comparison of agent evaluation frameworks (AWS)](https://builder.aws.com/content/3DxDNoUd7d9TAH91QkJEAwXZflG/how-to-evaluate-ai-agents-3-framework-comparison)
