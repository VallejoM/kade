# Contributing to Kade

Thank you for your interest. Kade is a reference AI platform and a learning project; contributions that make it clearer, more correct or more reproducible are the most valuable.

## Before you start

- Read the [vision](docs/vision.md) and the open [milestone](https://github.com/VallejoM/kade/milestones). Work follows the current milestone; ideas outside it go in an issue.
- Changes that affect the architecture need an [ADR](docs/adr/README.md). Open a proposal issue first if you are unsure.
- Be kind. This project follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Development environment

Required tools (installed versions are pinned in the repository as each milestone needs them):

- Docker, [kind](https://kind.sigs.k8s.io), kubectl and Helm for local mode
- [just](https://github.com/casey/just) as the command runner
- [uv](https://docs.astral.sh/uv/) for Python
- [pre-commit](https://pre-commit.com) for the hooks
- Terraform and the AWS CLI, only for cloud mode

Set up the hooks once:

```bash
just setup
```

Run every check that CI runs:

```bash
just lint
```

## Workflow

1. Pick or open an issue. Comment that you are working on it.
2. Create a branch from `main` named `<type>/<short-description>`, for example `feat/argocd-bootstrap`. The type is a Conventional Commits type.
3. Make small, focused commits using [Conventional Commits](https://www.conventionalcommits.org): `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, `test:`, `ci:`. The release notes are generated from them.
4. Sign off every commit to certify the [Developer Certificate of Origin](https://developercertificate.org): `git commit -s`.
5. Open a pull request using the template. Its title must follow Conventional Commits, because it becomes the squash commit on `main`. CI, the title check and the [DCO](https://github.com/apps/dco) check must be green.

## Releases

release-please opens a release pull request from the Conventional Commits on `main` and writes [CHANGELOG.md](CHANGELOG.md). Merging it tags the release.

- Versions stay at `0.x` until milestone M6. `v1.0.0` is the launch.
- While on `0.x`, `feat:` bumps the minor version and `fix:` the patch version. Breaking changes also bump only the minor version.
- Tags are plain `vX.Y.Z`.

## Conventions

The technical rules (pins, secrets, read-only agent path, telemetry, comments, writing style) and the known gotchas are in [AGENTS.md](AGENTS.md). They apply to humans too. In short:

- **Python:** uv for dependencies, Ruff for linting and formatting, ty for type checking, pytest for tests.
- **Shell:** ShellCheck runs in pre-commit on every `*.sh` file. Keep `justfile` recipes short and put longer logic in a script so that it is checked.
- **Workflows:** actionlint and zizmor run in pre-commit. Every job gets the least permissions it needs, with a comment saying why.

## Agent changes

Pull requests that change `workloads/triage-agent/`, its prompts or the default model run the eval subset in CI (from milestone M5). A regression beyond the threshold blocks the merge. Include the eval summary in the pull request description.

## License

By contributing, you agree that your contributions are licensed under the [Apache License 2.0](LICENSE).
