# Local mode

Runs Kade on a laptop with [kind](https://kind.sigs.k8s.io). No GPU is needed: model servers are [`llm-d-inference-sim`](https://github.com/llm-d/llm-d-inference-sim) replicas, and real answers come from an external API through the gateway. Local mode is the daily development loop and the CI target.

- Milestone: M1
- Reuses: kind, Argo CD, the agentgateway inference quickstart
- Builds: `kind-config.yaml`, the bootstrap behind `just up` and `just down`

## Done when

- `just up` creates the cluster, bootstraps Argo CD and syncs the `local` environment in under 15 minutes on a clean machine.
- `just down` removes everything.
- The CI smoke test runs the same steps in GitHub Actions.

## Requirements

Document here, once measured: minimum CPU and memory for the platform alone, and with the OpenTelemetry Demo (M2).
