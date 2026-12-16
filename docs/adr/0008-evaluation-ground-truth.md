# ADR-0008: Ground truth from labelled, injected incidents; deterministic scoring first

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

An SRE agent can only be improved if its diagnoses can be graded. Real incidents rarely come with a reliable root cause. How does Kade obtain ground truth and score investigations?

## Decision drivers

- Correctness over plausibility.
- Reproducibility from the repository.
- Comparability with public work.
- Resistance to self-grading bias (same author writes the agent, the scenarios and the runbooks).

## Considered options

1. Inject incidents, write the label before injection, score deterministically first and with an LLM judge second
2. LLM-as-judge on real or replayed incidents
3. Synthetic incident datasets only
4. An external benchmark only (o11y-bench)

## Decision outcome

Chosen option: **labelled, injected incidents**, with this scoring order:

1. Deterministic: component, cause class, evidence recall and validity, unsafe actions.
2. LLM judge: only the quality of the explanation, with a rubric, from a different model family than the agent, calibrated against human labels.
3. Repetition: three runs per scenario, reported as mean accuracy and as all-three consistency.

Injectors: [Chaos Mesh](https://chaos-mesh.org) for pod, network and HTTP faults; the OpenTelemetry Demo's flagd feature flags for application faults; scripts for platform events (spot interruption, bad rollout). External comparability: run [o11y-bench](https://github.com/grafana/o11y-bench), Grafana's open benchmark of agents on observability tasks against a real Grafana stack, with the same agent and model. Method details: [evaluation.md](../evaluation.md).

### Consequences

- Good: accuracy numbers mean something; regressions can be gated in CI.
- Good: o11y-bench complements Kade's live incidents with a public, synthetic-telemetry benchmark.
- Bad: injected incidents are cleaner than real ones. Mitigated with misleading scenarios (log injection, quality regressions without errors) and an explicit threats-to-validity section in the report.
- Bad: running scenarios costs cloud time. Mitigated by replaying recorded telemetry for the CI subset where possible.

### Confirmation

The M5 report is regenerated from stored records with one command and matches the published numbers.

### If this turns out to be wrong

If live injection is too slow or costly, move the main dataset to recorded incident snapshots and keep live runs for demos.

## More information

- How runs are executed: [ADR-0018](0018-inject-once-investigate-many.md) (proposed). How the scorer and the judge are validated: [ADR-0019](0019-validate-the-evaluator.md) (proposed).

- [Introducing o11y-bench](https://grafana.com/blog/o11y-bench-open-benchmark-for-observability-agents/)
- [Chaos Mesh](https://chaos-mesh.org)
