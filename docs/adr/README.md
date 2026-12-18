# Architecture decision records

Kade records every significant decision as an ADR in the [MADR](https://adr.github.io/madr/) format. Use [template.md](template.md) for new records.

Rules:

- One decision per file, numbered in order, never renumbered.
- Status is one of `proposed`, `accepted`, `superseded by ADR-NNNN` or `deprecated`.
- An accepted ADR is not edited to change the decision. Write a new ADR that supersedes it.
- Every ADR names the alternative to switch to if the decision turns out to be wrong. The project's scope rules rely on it.

| ADR | Decision | Status |
| --- | --- | --- |
| [0001](0001-record-architecture-decisions.md) | Record architecture decisions in MADR format | accepted |
| [0002](0002-reference-cloud.md) | Local mode on kind; cloud mode on Amazon EKS with self-managed Karpenter | accepted |
| [0003](0003-ai-gateway.md) | agentgateway as the single gateway for LLM, MCP and inference traffic | accepted |
| [0004](0004-inference-serving.md) | vLLM behind a Gateway API InferencePool with the llm-d router, scaled by KEDA | accepted |
| [0005](0005-default-model.md) | Qwen3.5-9B in FP8 as the default self-hosted model, EU provider as failover | proposed |
| [0006](0006-workloads.md) | OpenTelemetry Demo as the product tenant; own SRE agent plus HolmesGPT as baseline | accepted |
| [0007](0007-sre-agent-framework.md) | Build the SRE agent with Pydantic AI, not a hand-written loop | accepted |
| [0008](0008-evaluation-ground-truth.md) | Ground truth from labelled, injected incidents; deterministic scoring first | accepted |
| [0009](0009-telemetry.md) | OpenTelemetry GenAI conventions, Alloy pipeline, Grafana Cloud backend | accepted |
| [0010](0010-knowledge-service.md) | Read-only MCP servers for tools; `knowledge-mcp` over PostgreSQL and pgvector | accepted |
| [0011](0011-delivery.md) | GitOps with Argo CD, Terraform, pinned supply chain | accepted |
| [0012](0012-parametrised-root.md) | Render the app-of-apps from a Helm chart parametrised by environment and revision | accepted |
| [0013](0013-machine-checkable-labels.md) | Closed taxonomy and typed evidence matchers in incident labels | accepted |
| [0014](0014-tenant-budgets-in-tokens.md) | Tenant budgets are enforced in tokens; EUR is reported, not enforced | accepted, windows amended by [0022](0022-budget-windows.md) |
| [0015](0015-tenant-routes-in-platform-namespace.md) | One route and one policy per tenant, in the gateway namespace | accepted |
| [0016](0016-model-routing.md) | Route by model name with AgentgatewayModel, failover as a virtual model | proposed |
| [0017](0017-scale-from-zero.md) | Wake vLLM from zero on the endpoint picker's flow-control queue | proposed |
| [0018](0018-inject-once-investigate-many.md) | Inject each incident once, run every investigation against that window | proposed |
| [0019](0019-validate-the-evaluator.md) | Validate the scorer with golden verdicts and the judge against hand labels before reporting | proposed |
| [0020](0020-otel-demo-version.md) | OpenTelemetry Demo 3.2.0 for the shop tenant; AI faults from the agent's flags | accepted |
| [0021](0021-grafana-content-as-code.md) | Deliver dashboards and alert rules to Grafana Cloud with the grafana-operator | accepted |
| [0022](0022-budget-windows.md) | Token limits per minute and per hour at the gateway; monthly spend capped at the provider | accepted |
| [0023](0023-label-prefix.md) | Prefix Kade's Kubernetes labels with `kade.vallejom.github.io/` | accepted |
