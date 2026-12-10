# Tenant chart

Turns one tenant file from [`tenants/`](../../../tenants/README.md) into everything a tenant needs. This is the "platform as a product" layer: onboarding is a pull request.

- Milestone: M1 (v0), M6 (v1)
- Reuses: agentgateway policy resources, External Secrets, Grafana alerting and dashboards as code
- Builds: the chart itself

## Renders

| Resource | From tenant field | Milestone |
| --- | --- | --- |
| Namespace `tenant-<name>` with labels | `metadata.name` | M1 |
| NetworkPolicy: egress only to the gateway and DNS | always | M1 |
| Gateway key for the tenant (as an external secret) | `metadata.name` | M1 |
| Model allowlist and default model route | `spec.models` | M1 |
| Token rate limit and token budget | `spec.limits`, `spec.budget` | M1 |
| Request priority in the inference pool | `spec.priority` | M3 |
| MCP server and tool allowlist | `spec.mcp` | M4 |
| Content capture setting in the telemetry pipeline | `spec.telemetry.captureContent` | M2 |
| Budget alerts at the configured thresholds | `spec.budget.alertAtPercent` | M6 |
| SLO and burn-rate alerts | `spec.slo` | M6 |
| Tenant dashboard | always | M6 |

## Done when

Adding a valid file to `tenants/` and merging it creates all of the above with no manual steps, and removing the file removes them.
