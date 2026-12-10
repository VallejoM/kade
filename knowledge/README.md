# Knowledge

Runbooks and reviewed postmortems that `knowledge-mcp` indexes for the agents ([ADR-0010](../docs/adr/0010-knowledge-service.md)).

| Folder | Contents | Written by |
| --- | --- | --- |
| [`runbooks/`](runbooks/README.md) | How each component works, how it fails, which signals to check | Hand-written, one per component |
| [`postmortems/`](postmortems/README.md) | What happened in a past incident and why | Drafted by the eval harness after a correct verdict, then reviewed by a human |

## Rules

- Runbooks describe **components**, not scenarios. They must not contain the answer to a specific injected incident, or the evals would leak.
- Postmortems are merged only after human review.
- During evals, the postmortem of the scenario under test is excluded from retrieval (leave-one-out).
- Front matter on every document: `kind` (`runbook` or `postmortem`), `component`, and for postmortems `scenario_id` and `incident_id`.
