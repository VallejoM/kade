# ADR-0013: Closed taxonomy and typed evidence matchers in incident labels

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

[ADR-0008](0008-evaluation-ground-truth.md) promises deterministic scoring of component, cause class and evidence. The first incident schema stored all three as free text: `cause_class: pod_terminated` next to an agent answer such as `pod_killed`, and evidence like "ready endpoints of the InferencePool drop to zero". Comparing those needs interpretation, and in practice that means an LLM. How do labels and verdicts make "deterministic" true?

## Decision drivers

- The same record scores the same way every time, without a model in the loop.
- A rescoring after a scorer fix needs no new runs.
- Labels are written before injection and cannot be edited afterwards, so mistakes must be caught when the scenario is written.
- Little extra work for one maintainer.

## Considered options

1. Free text everywhere; an LLM decides whether the verdict matches the label
2. Free text with normalisation: lower case, synonyms, fuzzy string matching
3. Closed lists for component and cause class, typed evidence matchers
4. Closed lists for component and cause class only; evidence stays free text

## Decision outcome

Chosen option: **3, closed lists and typed matchers**, because it is the only option where every deterministic metric in [evaluation.md](../evaluation.md#metrics) is a comparison of values.

- `component` and `cause_class` are enums in the incident schema's `$defs`. The verdict may also say `unknown`.
- Expected evidence has a `match` object whose fields depend on its type (for example `k8s_event`: namespace, kind, reason). Cited evidence has a `reference` object the scorer can resolve (a query, a trace ID, an event). The rules per type are in [evaluation.md](../evaluation.md#labels-a-machine-can-check).
- Scenarios reuse the same `$defs`, so a scenario cannot declare a label the incident record would reject.

### Consequences

- Good: component and cause accuracy are equality checks; evidence recall and validity are queries against stored telemetry.
- Good: the agent's Pydantic output model uses the same enums, so a malformed verdict fails at the agent, not at scoring time.
- Bad: the agent answers from a list, which is easier than an open question and can inflate accuracy. Mitigated by `unknown`, by lists that cover every scenario of the catalogue (so the agent always chooses among more than ten classes), and by stating it in the report's threats to validity.
- Bad: HolmesGPT returns free text, so the baseline needs a mapping step onto the lists. That step must be a fixed prompt with structured output, reported separately, or the comparison is unfair.
- Bad: a new failure mode needs a schema change. That is intended: a new class is a reviewed decision, not a typo.

### Confirmation

- Invalid fixtures in `tests/schemas/invalid/` prove that labels with an unknown class, free-text evidence or an incomplete matcher are rejected.
- In M5, rescoring the stored records twice gives identical scores.

### If this turns out to be wrong

If typed matchers miss too much valid evidence (agents cite the right signal in a shape the rules do not accept), keep the closed lists and move evidence recall to an LLM matcher with the label and the cited evidence only, calibrated against human labels like the judge. Cost: the recall metric moves from "deterministic" to "LLM judge" in the report.

## Pros and cons of the options

### Free text and an LLM matcher

- Good: no schema work; tolerant of wording.
- Bad: the main accuracy number depends on a model, its version and its prompt; it is no longer ground truth.

### Free text with normalisation

- Good: no model in the loop.
- Bad: synonym lists grow with every new agent answer and are tuned after seeing results, which is a form of grading after the fact.

### Closed lists only

- Good: half the work; fixes component and cause accuracy.
- Bad: evidence recall, the metric that separates a lucky guess from an investigation, still needs interpretation.

## More information

- [evaluation.md](../evaluation.md)
- [ADR-0008](0008-evaluation-ground-truth.md)
- [Pydantic AI structured output](https://ai.pydantic.dev/output/)
