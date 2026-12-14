# Evals

Scores every investigation against the label written before the incident was injected, gates agent changes in CI, and produces the public report. Method: [docs/evaluation.md](../docs/evaluation.md). Decision: [ADR-0008](../docs/adr/0008-evaluation-ground-truth.md).

- Milestone: M5
- Reuses: [pydantic-evals](https://ai.pydantic.dev/evals/) for datasets, evaluators and judges; [o11y-bench](https://github.com/grafana/o11y-bench) for external comparison
- Builds: scorers, the report generator and the CI gate

## Incident records

Every incident is one JSON document that follows [`schema/incident.schema.json`](schema/incident.schema.json):

| Part | Written by | When |
| --- | --- | --- |
| `label` | Incident labeller | Before injection |
| `run` | Scenario runner | During the run |
| `verdict` | Agent | When the investigation ends |
| `scores` | Scorer | After the verdict |

An illustrative record is in [`examples/platform-vllm-pod-kill.json`](examples/platform-vllm-pod-kill.json); its values are made up to show the format. Example records are validated in pre-commit, and the invalid fixtures in [`tests/schemas/`](../tests/schemas/README.md) check that the schema rejects what it should.

## Planned layout

```text
evals/
  schema/        incident record schema
  examples/      illustrative records, validated in CI
  harness/       scorers, judge, runner (Python, uv)
  datasets/      stored incident records used for reports and the CI gate
  reports/       published eval reports
```
