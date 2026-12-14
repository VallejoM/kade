# Claude Code

@AGENTS.md

## Claude-specific

- Keep personal notes in `CLAUDE.local.md` (ignored by Git). Do not create a `CLAUDE.md` in a subfolder without importing `@AGENTS.md`: Claude Code reads `AGENTS.md` only when no `CLAUDE.md` exists or one imports it.
- Cloud sessions cannot change rulesets, repository settings or delete branches through the GitHub proxy. Give the maintainer the `gh api` command instead.
