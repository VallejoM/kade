# ADR-0018: Inject each incident once, run every investigation against that window

- Status: proposed
- Deciders: Kade maintainers

## Context and problem statement

[ADR-0008](0008-evaluation-ground-truth.md) runs every scenario live and repeats each run three times. The experiments in [evaluation.md](../evaluation.md) multiply that: 25 scenarios, 3 runs, `triage-agent` with and without `knowledge-mcp`, HolmesGPT, and three models. That is several hundred investigations. If each one injects the fault again, waits for the alert and cleans up, the evals do not fit 8 to 12 hours a week or the 150 EUR cloud budget. Grafana Cloud's free tier keeps metrics, logs and traces for 14 days. How are investigations run so that they are cheap, comparable and still score live telemetry?

## Decision drivers

- Cloud hours: a GPU node runs only while incidents are injected.
- Comparability: every agent, model and RAG setting should see the same incident, not a fresh one with different noise.
- Scoring needs the telemetry, and the free tier deletes it after 14 days.
- Labels are still written before injection.

## Considered options

1. Inject once per scenario; run all investigations against the frozen incident window, within the retention period; store what scoring needs with the record
2. Inject again for every investigation (the current reading of ADR-0008)
3. Export the window into a local Prometheus, Loki and Tempo and replay it, as o11y-bench does
4. Record tool calls and replay them (cassettes)

## Decision outcome

Chosen option: **inject once, investigate many**.

1. **Inject.** One injection per scenario, with its label written first. The runner records the incident window: injection time, alert time and end time.
2. **Investigate.** Every agent, model and knowledge setting investigates the same alert. Tools receive the window and query absolute time ranges inside it, so data written later does not change the answer. Each configuration runs three times; the three runs share the injection.
3. **Score at once.** Evidence validity (do the cited queries return data, do the trace IDs exist) is checked right after the verdict, and the query results are stored with the record. Rescoring later uses the stored results, as ADR-0013 already requires.
4. **Retention.** All investigations of a scenario finish within 10 days of its injection, leaving margin before the 14-day limit. A scenario that misses it is injected again, and the report says so.

The CI gate uses the stored records: the deterministic scorer reruns on stored verdicts and telemetry with no cloud. A live CI subset stays as ADR-0008 describes, in local mode with an API model under a hard budget.

### Consequences

- Good: injections fall from hundreds to 25 or so; cloud time is spent on investigations, not on waiting for faults.
- Good: every configuration sees the same incident, so differences come from the agent, model or knowledge setting.
- Bad: Pass^3 then measures the agent's variance on one incident, not the variance between injections. The report states it as a threat to validity; a small subset (five scenarios) is injected twice to estimate injection variance.
- Bad: the agent's tools must accept a fixed time window. HolmesGPT and the Grafana MCP server take time ranges, but each tool must be checked.
- Bad: an investigation of a frozen incident does not see a recovery or a second fault, which a live on-call engineer would.

### Confirmation

M4: the runner injects one scenario once, runs two configurations three times each against the window, and the record stores the window, the verdicts and the query results. Rescoring from the stored record gives the same scores with no network.

### If this turns out to be wrong

If tools cannot be pinned to a window, move to option 3: export the window into a local stack and run investigations there. It costs an exporter and a replay stack, but it removes the retention limit.

## Pros and cons of the options

### Inject once, investigate many

- Good: cheapest live option; same incident for every configuration.
- Bad: one injection sample per scenario; 14-day limit.

### Inject every time

- Good: each run is a full end-to-end incident.
- Bad: hundreds of injections; different noise each time, so configuration comparisons mix two sources of variance.

### Export and replay a local stack

- Good: no retention limit; fully reproducible.
- Bad: needs an exporter for three signals and a replay stack; the agent queries a stack that is not the one it runs against in production.

### Tool-call cassettes

- Good: cheapest replay; the OpenTelemetry Demo agent uses the same idea for its LLM calls.
- Bad: only replays the exact queries recorded. A different agent or model asks different queries and gets nothing, so it cannot compare configurations.

## More information

- [Grafana Cloud free tier retention](https://grafana.com/pricing/) (14 days, read on 16 Dec 2026)
- [o11y-bench](https://github.com/grafana/o11y-bench)
