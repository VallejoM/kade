# Repository rulesets

The rulesets applied to this repository, kept as code. GitHub does not read these files: apply a change with the API after it merges.

| File | Applies to | Enforces |
| --- | --- | --- |
| `main.json` | `main` | Pull request with squash merge only, linear history, no force push or deletion, required checks: `Lint and validate`, `Validate PR title`, `Local mode` and `DCO` |
| `branch-names.json` | Every other branch | New branches must start with a Conventional Commits type (`feat/`, `fix/`, `docs/`, ...); release-please and Renovate branches are allowed |

The `DCO` check comes from the [DCO app](https://github.com/apps/dco), which must be installed on the repository.

## Apply

```bash
# Create (first time)
gh api -X POST repos/VallejoM/kade/rulesets --input .github/rulesets/main.json

# Update an existing ruleset
id=$(gh api repos/VallejoM/kade/rulesets --jq '.[] | select(.name == "main") | .id')
gh api -X PUT "repos/VallejoM/kade/rulesets/$id" --input .github/rulesets/main.json
```

## Repository settings

These merge settings go with the rulesets and are set once:

```bash
gh api -X PATCH repos/VallejoM/kade \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=COMMIT_MESSAGES \
  -F delete_branch_on_merge=true
```
