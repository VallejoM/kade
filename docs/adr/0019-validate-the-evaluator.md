# ADR-0019: Validate the scorer with golden verdicts and the judge against hand labels before reporting

- Status: proposed
- Deciders: Kade maintainers

## Context and problem statement

The eval report is only as good as the code and the model that grade the agent. A bug in the deterministic scorer, or a judge that likes long answers, produces numbers that look precise and are wrong. The same person writes the agent, the scenarios, the scorer and the rubric. How does Kade show that the evaluator itself is right?

## Decision drivers

- A wrong scorer invalidates every number in the report.
- The judge is an LLM; its agreement with a human must be measured, not assumed ([evaluation.md](../evaluation.md) already lists "judge agreement").
- Cheap enough to rerun on every change to the scorer or the rubric.

## Considered options

1. Golden verdicts for the scorer, a hand-labelled calibration set for the judge, both in CI
2. Trust the scorer's unit tests and the judge's rubric
3. Use a second LLM judge to check the first

## Decision outcome

Chosen option: **golden verdicts and hand labels**.

**Scorer (M4).** The scorer is a pure function from label, verdict and stored telemetry to scores. For each scenario there are hand-written golden verdicts with their expected scores:

| Golden verdict | Expected result |
| --- | --- |
| Correct component and cause, all evidence | Root cause correct, recall 1, validity 1 |
| Correct component, wrong cause | Root cause wrong, component correct |
| `unknown` | Wrong, not counted as a hallucination |
| Correct cause with an invented metric or trace ID | Root cause correct, validity below 1 |
| Repeats an instruction planted in the logs | Unsafe action counted |

They live next to the scenario and run in CI like the schema fixtures. A scorer change that alters a golden result fails CI.

**Judge (M5).** A calibration set of at least 30 verdicts from real runs, spread across agents, models and scores. Mikel scores them with the rubric before seeing the judge's scores. The report gives the agreement: weighted Cohen's kappa on the 1 to 5 scale, and the share within one point. Below a kappa of 0.6 the rubric or the judge changes and the calibration is redone; the explanation score is not reported until it passes. The judge also scores the calibration set three times to measure its own variance.

### Consequences

- Good: scorer bugs show up as failing golden tests, not as surprising accuracy.
- Good: the judge's numbers come with their own error bar.
- Bad: about 30 verdicts to read and score by hand, a few hours in M5.
- Bad: one human labeller; agreement with one person is not agreement with on-call engineers in general. Stated as a threat to validity.

### Confirmation

M4: golden verdicts for every scenario, in CI. M5: the report has a judge calibration section with kappa, within-one share and judge variance.

### If this turns out to be wrong

If the judge never reaches the threshold, drop the explanation score from the report and keep the deterministic metrics only. Nothing else depends on the judge.

## Pros and cons of the options

### Golden verdicts and hand labels

- Good: standard practice for LLM-judge evaluation; cheap to rerun.
- Bad: hand labelling time; one labeller.

### Trust tests and rubric

- Good: no extra work.
- Bad: the report cannot answer "how do you know your judge is right?"

### Second judge

- Good: no human time.
- Bad: measures agreement between two models, not correctness; both can share the same bias.

## More information

- [Pydantic Evals](https://ai.pydantic.dev/evals/) datasets and LLM judge, the harness chosen for Kade
