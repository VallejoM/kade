# ADR-0021: Deliver dashboards and alert rules to Grafana Cloud with the grafana-operator

- Status: accepted (implemented in M1, issue #15)
- Deciders: Kade maintainers

## Context and problem statement

Kade's dashboards and alert rules live in Git ([dashboards/README.md](../../dashboards/README.md), [observability.md](../observability.md)), but the Grafana that shows them is Grafana Cloud, outside the cluster. Something has to carry them from Git to Grafana and keep them there. G1 needs an alert when a tenant runs out of budget, G5 needs each tenant file to bring its own alerts and dashboard, and M4 needs an alert to reach the investigation webhook. How do dashboards and alert rules get from Git to Grafana Cloud?

## Decision drivers

- One mechanism for dashboards, folders, alert rules and, from M4, contact points.
- Declared in Git and applied by Argo CD like everything else, so that drift is corrected and a tenant chart can render it.
- Secrets and personal data stay out of Git: the API token comes from `.env`.
- Nothing is pushed to Grafana when no Grafana is configured (CI, new clones).
- Kade does not take over what it does not own in the stack, such as the notification policy tree.

## Considered options

1. [grafana-operator](https://github.com/grafana/grafana-operator) in the cluster, with Grafana Cloud as an external instance; `GrafanaDashboard`, `GrafanaFolder`, `GrafanaAlertRuleGroup` and `GrafanaContactPoint` resources in Git
2. Grafana Git Sync for dashboards, plus `PrometheusRule` objects synced to the Grafana Cloud ruler by Alloy's `mimir.rules.kubernetes`
3. A `just` recipe that pushes JSON and rules through the Grafana HTTP API, or `grafanactl`
4. The Grafana Terraform provider

## Decision outcome

Chosen option: "Option 1", because it is the only one that covers dashboards and alerting with one declarative mechanism that Argo CD applies and a Helm chart can render.

- The operator runs in `kade-observability`, namespace-scoped (a Role, not a ClusterRole).
- A `Grafana` resource with `spec.external` points at the stack. Its URL is not in Git: `just argocd-bootstrap` passes `GRAFANA_URL` from `.env` to the root chart as `grafanaUrl`, and the `grafana` Application patches it in. With no URL or token in `.env`, the `grafana` Application is not created.
- The token belongs to a Grafana service account with the Editor role, created by hand in the stack. It is not the Grafana Cloud access policy token Alloy exports with, which cannot call the Grafana API.
- Alert rules are Grafana-managed. They have no contact point yet: the first one is the investigation webhook (M4), which each rule will name in `notificationSettings.receiver`. Kade does not manage the notification policy tree, because `GrafanaNotificationPolicy` replaces the whole tree.
- CI cannot reach Grafana, so `just render-grafana` validates the resources against their schemas instead.

### Consequences

- Good: the operator reconciles every resource every 10 minutes (`defaultResyncPeriod`). A dashboard edited by hand in Grafana went back to the Git version within that time in the local test.
- Good: the tenant chart (G5) can render per-tenant alert rules as one more resource, and the M4 webhook is one more `GrafanaContactPoint`.
- Good: Argo CD shows the sync state of each dashboard and rule, with a health check that turns Degraded when Grafana rejects one.
- Bad: one more operator, its CRDs and a long-lived Editor token in the cluster.
- Bad: every local cluster with the token writes to the same stack. Two clusters at different revisions overwrite each other's dashboards until the next resync.
- Bad: dashboards and rules are not deployed in CI, only validated against their schemas.

### Confirmation

`just up` with the token in `.env` creates the Kade folder, the gateway dashboard and the alert rules. `just smoke` produces 429 responses and the rate limit alert fires. Scaling `argocd-repo-server` to 0 fires the repo server alert after 5 minutes. A dashboard edited in the Grafana UI is back to the Git version after the next resync.

### If this turns out to be wrong

Move dashboards to Git Sync (option 2) and rules to `PrometheusRule` with Alloy's ruler sync. The dashboard JSON does not change; the alert rules have to be rewritten from Grafana-managed rules into Prometheus rule format.

## Pros and cons of the options

### grafana-operator

- Good, because dashboards, folders, alert rules, contact points and notification templates are all CRDs.
- Good, because Argo CD has built-in health checks for some of its kinds and the conditions are standard.
- Bad, because the built-in Argo CD health checks report Healthy when a resource matches no Grafana instance. Kade overrides them for the whole API group with a wildcard in `resource.customizations`.
- Bad, because Grafana rejects a rule that links a dashboard without a panel, and the operator only reports it in a condition. Without the health check the `grafana` Application stays Healthy with no rules in Grafana.

### Git Sync plus PrometheusRule

- Good, because Git Sync is generally available since April 2026 and needs nothing in the cluster for dashboards.
- Bad, because Git Sync covers only dashboards and folders, so alerts need a second mechanism.
- Bad, because `mimir.rules.kubernetes` in k8s-monitoring 4.6.4 hangs off a `prometheus` destination, while Kade exports over OTLP, and it needs the Prometheus Operator CRDs.
- Bad, because the repository connection is configured by hand in the Grafana UI.

### A push recipe

- Good, because it is the smallest change.
- Bad, because nothing corrects drift and nothing runs it after a merge.

### Terraform

- Good, because the provider covers every Grafana resource and Kade uses Terraform in M3.
- Bad, because it adds state for local mode and runs outside Argo CD, so a tenant chart cannot render it.

## More information

- [grafana-operator: external Grafana instances](https://grafana.github.io/grafana-operator/docs/examples/grafana/external_grafana/readme)
- [Git Sync generally available](https://grafana.com/whats-new/2026-04-20-git-sync-for-grafana-dashboards-and-folders-now-generally-available/)
- [ADR-0009](0009-telemetry.md) telemetry, [ADR-0012](0012-parametrised-root.md) parametrised root
