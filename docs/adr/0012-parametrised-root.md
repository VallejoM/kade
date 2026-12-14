# ADR-0012: Render the app-of-apps from a Helm chart parametrised by environment and revision

- Status: proposed
- Deciders: Kade maintainers

## Context and problem statement

The root Application and every child that reads this repository had `targetRevision: main` written in them. The Local mode CI job therefore deployed `main`, not the pull request, and went green with changes it never applied. Testing a branch meant editing two files by hand, and cloud mode (M3) would have needed a copy of every Application. How does one root deploy any environment at any Git revision?

## Decision drivers

- CI must deploy the exact commit under test.
- Testing a branch on a laptop is one parameter, with no file edits.
- One set of Applications for `local` and `cloud`; differences live in values.
- No new component: only Argo CD and Helm, which Kade already uses.

## Considered options

1. The root is a small Helm chart; the revision and environment are values that the root passes to its children.
2. One Kustomize overlay per environment that patches `targetRevision`.
3. An ApplicationSet with a Git or pull request generator.
4. Keep plain manifests and rewrite `main` with `sed` in CI.

## Decision outcome

Chosen option: "Option 1", because one value reaches every child, Argo CD renders Helm natively, and the same chart serves `local` and `cloud` with no copies.

`just argocd-bootstrap` renders only the root Application from the chart (`bootstrap=true`) with `KADE_REVISION`, default `main`, and applies it. Argo CD then renders the same chart with `bootstrap=false`, so the root does not manage itself, and passes `revision` to every child that reads this repository, including the `$values` source of `argocd`.

### Consequences

- Good: CI deploys `head.sha` of the pull request and asserts that the root synced that commit.
- Good: `KADE_REVISION=feat/x just up` tests a pushed branch end to end.
- Bad: child manifests are Helm templates. Every value that reads this repository must use `{{ .Values.revision }}`; a hard-coded `main` brings the problem back without any error.
- Bad: `templates/root.yaml` is not valid YAML, so the YAML linters skip it. The Local mode job renders it on every change.

### Confirmation

The Local mode job deploys the pull request's commit and fails unless every Application is Synced and Healthy and the root is at that commit.

### If this turns out to be wrong

Kustomize overlays (option 2). Switching costs one overlay per environment and a patch per child that reads this repository.

## Pros and cons of the options

### Option 1: Helm chart

- Good, because one value reaches every child, including multi-source `$values` references.
- Bad, because manifests become templates and the root needs a bootstrap flag.

### Option 2: Kustomize overlays

- Good, because manifests stay plain YAML.
- Bad, because each overlay patches each child by name, and a revision for CI still needs an edit at run time.

### Option 3: ApplicationSet

- Good, because the pull request generator creates one environment per pull request.
- Bad, because Kade runs one environment per cluster, and the generator needs a GitHub token in the cluster.

### Option 4: `sed` in CI

- Good, because it needs no change to the manifests.
- Bad, because it rewrites files at run time, does nothing for laptops and multiplies with every child.

## More information

- [Argo CD cluster bootstrapping](https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/)
- [Argo CD Helm sources](https://argo-cd.readthedocs.io/en/stable/user-guide/helm/)
- [ADR-0011](0011-delivery.md)
