# ADR-0001: Record architecture decisions

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

Kade combines many fast-moving open-source projects. Choices that look obvious now will be questioned later, by the maintainer, by contributors and in interviews. How do we keep the reasoning behind each choice available and honest?

## Decision drivers

- Decisions must be explainable without the person who made them.
- The project is a learning vehicle; the reasoning is part of the output.
- Scope control needs a pre-agreed fallback for every major component.

## Considered options

1. Architecture decision records in MADR format, in the repository
2. A single design document
3. Decisions in issues and pull requests only

## Decision outcome

Chosen option: "ADRs in MADR format", because they keep each decision small, reviewable in pull requests, versioned with the code, and they are a widely recognised practice.

Every ADR in Kade adds one section to the MADR template: **If this turns out to be wrong**, naming the alternative to switch to. The roadmap's "blocked for a week means switch" rule depends on it.

### Consequences

- Good: decisions and their evidence are reviewable and linkable from the docs.
- Bad: ADRs must be kept in step with reality; a stale ADR is worse than none.

### Confirmation

Every pull request that changes a component listed in [components.md](../components.md) either references an ADR or adds one.

## More information

- [MADR](https://adr.github.io/madr/)
