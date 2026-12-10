# Kade documentation

The documentation follows the [Diátaxis](https://diataxis.fr) split: explanation and reference live here today; tutorials and how-to guides are added as each milestone ships.

## Explanation

- [Vision and goals](vision.md): purpose, goals with success criteria, non-goals, definition of done for v1.
- [Architecture](architecture.md): layers, request flows, tenancy, deployment modes, failure modes, cost model.
- [Evaluation](evaluation.md): ground-truth methodology, incident catalogue, metrics, CI gate.
- [Observability](observability.md): telemetry model, semantic conventions, dashboards, SLOs.
- [Security](security.md): threat model and controls.

## Reference

- [Components and reuse map](components.md)
- [Architecture decision records](adr/README.md)
- [Tenant file format](../tenants/README.md)
- [Incident label format](../evals/README.md)

## Planning and analysis

- [Roadmap](roadmap.md): milestones, tasks, exit criteria, scope rules.
- [Prior art](analysis/prior-art.md): similar projects and how Kade relates to them.

## Writing conventions

- English, plain and specific. Short paragraphs, tables for comparisons.
- Every claim about an external project links to its documentation or repository.
- Versions are pinned in [components.md](components.md) when a component is first deployed, not before.
- A decision that changes the architecture gets an ADR. A decision that changes scope gets an update to the roadmap.
