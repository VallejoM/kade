# ADR-0011: GitOps with Argo CD, Terraform, and a pinned supply chain

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

Kade must be reproducible from the repository, in two environments, by one maintainer, without leaking secrets or pulling compromised dependencies. How is it built and delivered?

## Decision drivers

- Same deployment model locally and in the cloud.
- Everything in Git, including tenants, dashboards and scenarios.
- No secrets in the repository; no long-lived cloud keys in CI.
- Supply-chain hygiene that matches current community practice.

## Considered options

1. Argo CD app-of-apps, Terraform for cloud infrastructure, External Secrets, Renovate, release-please
2. Flux, Terraform, SOPS
3. Plain Helm and scripts

## Decision outcome

Chosen option: **Argo CD with an app-of-apps per environment, Terraform for cloud infrastructure, External Secrets Operator with AWS Secrets Manager in the cloud and a local `.env` file locally.**

Supply chain and repository practices:

- Container images pinned by digest; GitHub Actions pinned by commit SHA; Python dependencies locked with hashes by uv. Renovate proposes all upgrades.
- Conventional Commits; release-please generates the changelog and releases.
- pre-commit runs formatting, linting, schema validation and secret scanning before every commit; CI runs the same hooks.
- GitHub OIDC to a narrowly scoped AWS role for CI; no static keys.
- OpenSSF Scorecard runs on `main`; SBOMs and signatures for Kade's own images from M6.
- Python: uv, Ruff and ty, which are the current community defaults ([KDnuggets](https://www.kdnuggets.com/python-project-setup-2026-uv-ruff-ty-polars)); ty is in beta, so Pyright is the fallback.

### Consequences

- Good: a fresh clone plus credentials reproduces each environment.
- Bad: Argo CD adds a bootstrap step to local mode; mitigated by `just up`.

### Confirmation

CI checks on every pull request; Scorecard score tracked; a fresh-clone test before each release.

### If this turns out to be wrong

Flux is a drop-in replacement for the GitOps layer; the Helm values do not change.

## What M1 changed

The decision holds. Traps and additions from M1, most of them also in the gotchas of [AGENTS.md](../../AGENTS.md#gotchas):

| Finding | Consequence |
| --- | --- |
| The root Application rendered `main` for some apps, so CI deployed `main`, not the PR | The app-of-apps is a chart parametrised by revision ([ADR-0012](0012-parametrised-root.md)) |
| Helm 4 applies server-side and conflicts with the `argocd-controller` field manager | `just argocd-reinstall` passes `--force-conflicts` on Helm 4 only |
| Argo CD keeps showing Synced when the repo server is down | One alert rule on the repo server's availability |
| Argo CD's built-in health checks call some CRs Healthy when they are not (grafana-operator resources with no matching instance, the Alloy CR) | Custom Lua health checks in `bootstrap/argocd-values.yaml` |
| Helm renders large integers from values as `1e+06` | `int64` in templates |
| A path-filtered workflow cannot be a required check | Local mode always reports one `Local mode` result |
| Render checks ran only in Local mode, which was not required | `just render-tenants` and `just render-grafana` run in the required `Lint and validate` job |
| CI pulls from Docker Hub and sometimes gets 429 | New images come from registries without that limit where possible (ECR Public for BusyBox); `kindest/node` and Alloy still come from Docker Hub |
| Rulesets and repository settings cannot be changed from the agent sessions | They are code in `.github/rulesets/`, applied by the maintainer with `gh api` |

## More information

- [Argo CD](https://argo-cd.readthedocs.io)
- [Renovate](https://docs.renovatebot.com)
- [release-please](https://github.com/googleapis/release-please)
- [OpenSSF Scorecard](https://scorecard.dev)
