# GitOps (Argo CD)

Everything inside the cluster is deployed by Argo CD from this directory ([ADR-0011](../../docs/adr/0011-delivery.md)).

- Milestone: M1 (local), M3 (cloud)
- Reuses: upstream Helm charts for every component listed in [components.md](../../docs/components.md)
- Builds: the app-of-apps and per-environment values

## Planned layout

```text
gitops/
  bootstrap/            Argo CD itself and the root application
  apps/                 one Application per component (gateway, inference, mcp, knowledge, chaos, observability, tenants)
  environments/
    local/              values for kind
    cloud/              values for EKS (GPU overlays, Pod Identity, External Secrets)
```

## Rules

- Chart versions and image digests are pinned here and recorded in `docs/components.md`.
- Environment differences live only in `environments/`; the applications are shared.
- Tenants are not listed by hand: an ApplicationSet renders one tenant chart per file in `tenants/`.
