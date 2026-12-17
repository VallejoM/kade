# ADR-0022: Token limits per minute and per hour at the gateway; monthly spend capped at the provider

- Status: accepted
- Deciders: Kade maintainers
- Amends: [ADR-0014](0014-tenant-budgets-in-tokens.md)

## Context and problem statement

[ADR-0014](0014-tenant-budgets-in-tokens.md) put a daily token limit (`limits.tokensPerDay`) and a monthly external budget (`budget.externalTokensPerMonth`) in the tenant file, both to be enforced by a global rate-limit service (#12). Kade's clusters do not live that long. Local mode runs while someone works, and cloud mode is created and destroyed in each session. A rate-limit service in the cluster loses its counters with the cluster, so a monthly budget restarts at zero every session. The telemetry cannot stand in for it either: the Grafana Cloud free tier keeps 14 days, so a 30-day sum cannot be computed or alerted on. What windows can Kade actually enforce, and what stops real spend on external providers?

## Decision drivers

- The tenant file promises only what something enforces ([ADR-0014](0014-tenant-budgets-in-tokens.md)).
- G1: a tenant over its limit gets 429 and an alert fires.
- No new component unless it adds something v1 needs. High availability is a non-goal, so v1 runs one gateway replica.
- The money limit has to hold even when no cluster is running and even if Kade's own configuration is wrong.

## Considered options

1. Local token limits per minute and per hour at the gateway; the monthly money cap set at each external provider
2. The global rate-limit service of #12 with daily and monthly windows, as ADR-0014 planned
3. Option 2 with the rate-limit service's Redis outside the cluster, so counters survive sessions

## Decision outcome

Chosen option: "Option 1", because it is the only one whose windows fit clusters that live for hours, it needs no new component, and the provider's own cap is the only limit that holds when Kade is not running.

| Field | Meaning | Enforced by |
| --- | --- | --- |
| `limits.tokensPerMinute` | Input plus output tokens per minute, all of the tenant's traffic | Local token rate limit, `unit: Minutes` (unchanged) |
| `limits.tokensPerHour` | Input plus output tokens per hour, all of the tenant's traffic. Replaces `tokensPerDay` | Local token rate limit, `unit: Hours`, in the same policy |
| `budget.externalTokensPerHour` | Input plus output tokens per hour to external providers (`kade-eu`, `kade-judge`), failover included. Replaces `externalTokensPerMonth`. `0` means no external traffic | Rendered with external routing in #10: no external route or failover for `0`, otherwise a local token limit on external traffic only |
| Monthly spend | Money per month across all tenants | The spending limit on Kade's account at each external provider, set by hand when the key is created. Not in the tenant file |

agentgateway v1.8.1 checks every entry of `rateLimit.local` and rejects the request if any bucket is empty; tokens charged to the other buckets are given back.

### Consequences

- Good: every field maps to a mechanism that exists in agentgateway v1.8.1, and #12 is no longer needed.
- Good: the monthly money cap does not depend on the cluster, its configuration or its uptime.
- Good: "Tenant rate limited" ([observability](../observability.md)) is G1's alert. A 429 from either window fires it.
- Bad: the counters live in the gateway pod. A restart refills both buckets, and so does every new session. The hourly limit protects shared capacity within a session; it is not a cumulative budget.
- Bad: each bucket refills all at once at the end of its interval, so a burst across an hourly refill can pass almost twice the hourly limit.
- Bad: limits are per gateway replica. With more than one replica the effective limit multiplies. v1 runs one replica; adding one needs #12 again.
- Bad: the provider cap is per account, not per tenant. A tenant can still spend the whole month's external money; the per-tenant hourly limit and the dashboard are what spread it.
- Bad: whether agentgateway can limit tokens on external traffic only (a conditional local limit on the provider) is not checked yet. If it cannot, `externalTokensPerHour` above `0` is reported, not enforced, and #10 must say so.

### Confirmation

- `just render-tenants` renders two local limits per tenant and kubeconform accepts them.
- The CI smoke test still gets 429 from the per-minute limit with both entries in the policy.
- Exercise: set `tokensPerHour` below `tokensPerMinute` on a test tenant and check that the 429 now comes from the hourly bucket (`x-ratelimit-reset` close to an hour).
- Issue #10 checks the external limit, or records that it cannot be enforced.

### If this turns out to be wrong

If cumulative budgets across sessions become necessary, take option 3: the global rate-limit service with Redis outside the cluster (a managed instance in cloud mode). The tenant schema would gain daily or monthly fields again, and #12 would come back with its own ADR for the new service.

## Pros and cons of the options

### Local per-minute and per-hour limits, provider cap

- Good, because it is native in agentgateway and already deployed.
- Good, because the money limit holds when Kade is down or wrong.
- Bad, because nothing accumulates across sessions.

### Global rate-limit service in the cluster

- Good, because it has daily and monthly windows and counts across replicas.
- Bad, because its counters reset with every cluster, so the long windows promise what they cannot keep.
- Bad, because it is a new service and a Redis to run, for a replica count v1 does not have.

### Global rate-limit service with external Redis

- Good, because counters survive sessions.
- Bad, because local mode would need a Redis that outlives the laptop cluster, and cloud mode a paid managed one, against the budget and the "destroy everything" session model.

## More information

- agentgateway v1.8.1: `LocalRateLimit` units `Seconds`, `Minutes` and `Hours` in `controller/api/v1alpha1/agentgateway/agentgateway_policy_types.go`; every local limit checked and charged, and refunded on rejection, in `crates/agentgateway/src/proxy/httpproxy.rs`
- Grafana Cloud free tier retention: [pricing](https://grafana.com/pricing/)
- [ADR-0014](0014-tenant-budgets-in-tokens.md), [ADR-0016](0016-model-routing.md), issues #10 and #12
