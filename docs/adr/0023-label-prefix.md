# ADR-0023: Label prefix under a domain the project controls

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

Kade's own labels used the prefix `kade/`: `kade/pool` on nodes, `kade/tenant` on tenant namespaces and key Secrets, `kade/model` on model server pods and `kade/grafana` on Grafana resources. Kubernetes only requires a prefix to be a DNS subdomain, so `kade/` is valid, but the [label conventions](https://kubernetes.io/docs/concepts/overview/working-with-objects/labels/#syntax-and-character-set) expect a domain you control, so that two tools never claim the same key. `kade/model` is in the selector of the simulator Deployment, which is immutable, and in the `matchLabels` of the InferencePool. After M2 more workloads select on these labels, and changing the prefix then means recreating Deployments. Which prefix should Kade use?

## Decision drivers

- Follow the Kubernetes convention without caveats.
- Change it once, before M2, while clusters are ephemeral and few objects select on it.
- No cost: no domain to buy or renew.

## Considered options

1. `kade.vallejom.github.io/`, a subdomain of the GitHub Pages domain that GitHub reserves for the maintainer's account
2. `kade.dev/`, short and conventional-looking, but a domain the project does not own
3. Keep `kade/` and record it as a deliberate exception

## Decision outcome

Chosen option: "`kade.vallejom.github.io/`", because it is the only option that is a domain the project controls, at no cost. The label names stay the same: `pool`, `tenant`, `model`, `grafana`.

### Consequences

- Good: the keys follow the convention and cannot collide with another tool's labels.
- Good: decided before M2, when only the simulator Deployment and the pool select on `model`.
- Bad: longer keys in selectors and `kubectl -L`.
- Bad: a running local cluster cannot be updated in place: node labels come from `kind-config.yaml` and a Deployment selector is immutable. Recreate it with `just down && just up`.
- Not affected: telemetry attributes (`kade.tenant.id`) and Prometheus labels (`kade_tenant_id`) are not Kubernetes labels and keep their names.

### Confirmation

The Local mode job creates a new cluster with the new node labels, the endpoint picker finds the simulator by `kade.vallejom.github.io/model`, `just tenant-keys` finds tenants by `kade.vallejom.github.io/tenant`, and `just smoke` passes.

### If this turns out to be wrong

If the project moves to its own domain, replace the prefix in one change, the same way, before the cloud environment is long-lived. The cost is a search and replace plus recreating Deployments whose selectors use it.

## Pros and cons of the options

### `kade.vallejom.github.io/`

- Good, because the account owner controls the domain and it costs nothing.
- Bad, because it is long and ties the keys to one GitHub account; a fork keeps the original prefix unless it changes it.

### `kade.dev/`

- Good, because it is short and reads like a project domain.
- Bad, because the project does not own it, which is what the convention asks to avoid.

### Keep `kade/`

- Good, because nothing changes.
- Bad, because it is a bare word, not a domain, and every reviewer who knows the convention flags it.

## More information

- [Labels: syntax and character set](https://kubernetes.io/docs/concepts/overview/working-with-objects/labels/#syntax-and-character-set)
- Raised in the best-practices review of 2026-12-18 (#59).
