# Components and reuse map

Kade's rule: **reuse an existing open-source project for every capability where one exists, and build only the glue and what is genuinely missing.** This page lists every component, why it was chosen, what was considered instead, and what Kade builds on top.

## Reused components

| Capability | Component | Why this one | Alternatives considered | Decision |
| --- | --- | --- | --- | --- |
| Local Kubernetes | [kind](https://kind.sigs.k8s.io) | Standard for local and CI clusters | k3d, minikube | [ADR-0002](adr/0002-reference-cloud.md) |
| Cloud Kubernetes | [Amazon EKS](https://aws.amazon.com/eks/) via [terraform-aws-modules/eks](https://github.com/terraform-aws-modules/terraform-aws-eks) | Most common for AI platforms on Kubernetes; maintainer can move fast and spend time on the GPU and AI layers | GKE, Nebius Managed Kubernetes, EKS Auto Mode, k3s on a VM | [ADR-0002](adr/0002-reference-cloud.md) |
| Node autoscaling | [Karpenter](https://karpenter.sh) | Spot GPU NodePools, consolidation, interruption handling | Cluster Autoscaler, EKS Auto Mode (managed Karpenter) | [ADR-0002](adr/0002-reference-cloud.md) |
| GPU enablement | [NVIDIA GPU Operator](https://github.com/NVIDIA/gpu-operator) | Device plugin and DCGM exporter in one operator | Device plugin and DCGM exporter installed separately | [ADR-0004](adr/0004-inference-serving.md) |
| AI gateway | [agentgateway](https://agentgateway.dev) | One data plane for LLM, MCP and inference traffic; Gateway API native; emits `gen_ai.*` telemetry; token budgets per key | LiteLLM proxy, Envoy AI Gateway, kgateway, a custom gateway | [ADR-0003](adr/0003-ai-gateway.md) |
| Inference routing | [Gateway API Inference Extension](https://gateway-api-inference-extension.sigs.k8s.io) (InferencePool) with the [llm-d](https://llm-d.ai) router as endpoint picker | Kubernetes SIG standard for inference-aware load balancing; agentgateway is a conformant implementation | Plain Service (round robin), vLLM production-stack router, KServe | [ADR-0004](adr/0004-inference-serving.md) |
| Model server | [vLLM](https://docs.vllm.ai) | De facto open-source serving engine; rich Prometheus metrics; OTLP tracing | SGLang, TGI, NVIDIA NIM | [ADR-0004](adr/0004-inference-serving.md) |
| Model server simulator | [llm-d-inference-sim](https://github.com/llm-d/llm-d-inference-sim) | Mimics vLLM's API and metrics without a GPU; enables local mode and multi-replica routing demos | Mock servers, real vLLM on CPU | [ADR-0004](adr/0004-inference-serving.md) |
| Inference autoscaling | [KEDA](https://keda.sh) | Scale on `vllm:num_requests_waiting`, scale to zero | HPA with custom metrics adapter | [ADR-0004](adr/0004-inference-serving.md) |
| Load generation and benchmarks | [GuideLLM](https://github.com/vllm-project/guidellm) | SLO-aware LLM benchmarking from the vLLM project | NVIDIA AIPerf, vLLM benchmark scripts | [ADR-0004](adr/0004-inference-serving.md) |
| Product workload | [OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo) 3.x | Real microservices plus an instrumented AI stack (LangGraph agent, MCP server, chatbot, product reviews) and feature flags for failures | A custom demo app | [ADR-0006](adr/0006-workloads.md) |
| SRE agent framework | [Pydantic AI](https://ai.pydantic.dev) | Typed structured output, MCP client, native OpenTelemetry, companion eval library | Hand-written loop, LangGraph, OpenAI Agents SDK, Strands | [ADR-0007](adr/0007-sre-agent-framework.md) |
| Third-party SRE agent (baseline) | [HolmesGPT](https://github.com/robusta-dev/holmesgpt) | CNCF Sandbox AI SRE agent; works with any LLM provider and MCP servers | k8sgpt | [ADR-0006](adr/0006-workloads.md) |
| Telemetry tools | [Grafana MCP server](https://github.com/grafana/mcp-grafana) | Official; read-only mode; emits OTel traces with MCP semantic conventions | Custom tools over Grafana APIs | [ADR-0010](adr/0010-knowledge-service.md) |
| Trace tools | [Tempo MCP server](https://grafana.com/docs/tempo/latest/api_docs/mcp-server/) | TraceQL search and metrics over MCP, built into Tempo | Grafana MCP only | [ADR-0010](adr/0010-knowledge-service.md) |
| Cluster tools | [Kubernetes MCP server](https://github.com/containers/kubernetes-mcp-server) | `--read-only` mode, streamable HTTP, TOML configuration | Flux159/mcp-server-kubernetes, custom tools | [ADR-0010](adr/0010-knowledge-service.md) |
| Vector store | PostgreSQL with [pgvector](https://github.com/pgvector/pgvector), run by [CloudNativePG](https://cloudnative-pg.io) | Familiar SQL, one operator, enough for thousands of chunks | Qdrant, OpenSearch, Weaviate | [ADR-0010](adr/0010-knowledge-service.md) |
| Chaos engineering | [Chaos Mesh](https://chaos-mesh.org) | CNCF project; pod, network, HTTP and stress faults as CRDs | LitmusChaos, Krkn, AWS FIS | [ADR-0008](adr/0008-evaluation-ground-truth.md) |
| Evaluation library | [pydantic-evals](https://ai.pydantic.dev/evals/) | Datasets, custom evaluators and LLM judges in code, OTel-aware | DeepEval, Inspect | [ADR-0008](adr/0008-evaluation-ground-truth.md) |
| External benchmark | [o11y-bench](https://github.com/grafana/o11y-bench) | Open benchmark of agents on observability tasks against a real Grafana stack | None comparable | [ADR-0008](adr/0008-evaluation-ground-truth.md) |
| Telemetry pipeline | [Grafana Alloy](https://grafana.com/docs/alloy/latest/) via the [k8s-monitoring Helm chart](https://github.com/grafana/k8s-monitoring-helm) | OTel-native collector distribution; maintainer runs it in production | OpenTelemetry Collector | [ADR-0009](adr/0009-telemetry.md) |
| Dashboards and alert rules as code | [grafana-operator](https://github.com/grafana/grafana-operator) | Dashboards, folders, alert rules and contact points as CRDs that Argo CD applies; manages Grafana Cloud as an external instance | Grafana Git Sync with `PrometheusRule`, a push script, Terraform | [ADR-0021](adr/0021-grafana-content-as-code.md) |
| Telemetry backend | [Grafana Cloud](https://grafana.com/products/cloud/) free tier | Traces, metrics, logs and Agent Observability without running backends | Self-hosted LGTM, Langfuse, Dash0 | [ADR-0009](adr/0009-telemetry.md) |
| GitOps | [Argo CD](https://argo-cd.readthedocs.io) | App-of-apps, same model in local and cloud | Flux | [ADR-0011](adr/0011-delivery.md) |
| Infrastructure as code | [Terraform](https://www.terraform.io) | Standard for AWS; maintainer's daily tool | OpenTofu, CDK | [ADR-0011](adr/0011-delivery.md) |
| Secrets | [External Secrets Operator](https://external-secrets.io) with AWS Secrets Manager | No secrets in Git, same interface in every environment | Sealed Secrets, SOPS | [ADR-0011](adr/0011-delivery.md) |
| Python tooling | [uv](https://docs.astral.sh/uv/), [Ruff](https://docs.astral.sh/ruff/), [ty](https://docs.astral.sh/ty/), pytest | Current community default for new Python projects | Poetry, mypy, Pyright | [ADR-0011](adr/0011-delivery.md) |
| Repository hygiene | pre-commit, [Renovate](https://docs.renovatebot.com), [release-please](https://github.com/googleapis/release-please), [OpenSSF Scorecard](https://scorecard.dev), [actionlint](https://github.com/rhysd/actionlint), [ShellCheck](https://www.shellcheck.net), [zizmor](https://docs.zizmor.sh), [action-semantic-pull-request](https://github.com/amannn/action-semantic-pull-request), [DCO app](https://github.com/apps/dco) | Automated updates, changelog and security posture | Dependabot | [ADR-0011](adr/0011-delivery.md) |

## Reference implementations to start from

Copy patterns from these instead of starting from a blank file.

| Need | Start from |
| --- | --- |
| EKS with Karpenter GPU NodePools, GPU drivers and monitoring | [awslabs/ai-on-eks](https://github.com/awslabs/ai-on-eks) inference infrastructure and [terraform-aws-modules/eks](https://github.com/terraform-aws-modules/terraform-aws-eks) Karpenter examples |
| Gateway, InferencePool, endpoint picker and simulator wired together | agentgateway's [inference routing quickstart](https://agentgateway.dev/docs/kubernetes/latest/inference/) |
| vLLM behind the inference gateway with tested defaults | llm-d [optimized baseline guide](https://github.com/llm-d/llm-d/tree/main/guides/optimized-baseline) (formerly "intelligent inference scheduling"), reduced to one replica |
| vLLM flags for the default model | [vLLM recipes](https://recipes.vllm.ai) for the chosen model |
| vLLM on EKS with weights streamed from S3 | AWS guide [Load and serve models on Amazon EKS](https://docs.aws.amazon.com/eks/latest/userguide/ml-inference-load-serve-model.html) |
| Alloy on Kubernetes with Grafana Cloud | [k8s-monitoring Helm chart](https://github.com/grafana/k8s-monitoring-helm) examples |
| An instrumented agent, MCP server and chatbot | [OpenTelemetry Demo agent service](https://opentelemetry.io/docs/demo/services/agent/) |
| Agent tasks on a real Grafana stack, and their grading | [o11y-bench](https://github.com/grafana/o11y-bench) task format |
| A simulated vLLM fleet with GPU and LLM dashboards | Grafana dashboard [vLLM Serving Overview (tested GPU-free)](https://grafana.com/grafana/dashboards/25620-vllm-serving-overview-tested-gpu-free/) |

## What Kade builds

| Component | What it is | Why it does not exist upstream |
| --- | --- | --- |
| Tenant chart (`platform/charts/tenant`) | Turns one tenant file into namespace, NetworkPolicy, gateway key and policies, external secret, budget and SLO alerts, and a dashboard | Tenancy conventions are organisation-specific; this is the "platform as a product" layer |
| `triage-agent` (`workloads/triage-agent`) | SRE investigation agent: alert in, structured verdict out | Exists in many forms; built here on purpose to learn agent design and to have a controllable subject for the evals, with HolmesGPT as the external baseline |
| `knowledge-mcp` (`workloads/knowledge-mcp`) | MCP server for runbook and postmortem retrieval over pgvector | Small and specific to Kade's knowledge layout |
| Incident labeller and scenario catalogue (`chaos/`) | Writes the ground-truth label before each injection and runs the scenario | No existing tool couples fault injection with eval labels |
| Eval harness and report (`evals/`) | Scores verdicts against labels, gates CI, produces the public report | The scoring model (root cause, evidence, Pass^3, cost) is the project's contribution |
| Dashboards (`dashboards/`) | Platform, gateway and cost, inference and GPU, investigations, evals | Assembled from upstream dashboards where they exist |

## Version pins

Filled in when each component is first deployed, so that every pin is a version that actually ran.

| Component | Version | Pinned in | Milestone |
| --- | --- | --- | --- |
| kind and node image | kind `v0.33.0`; `kindest/node:v1.37.0` by digest | `platform/local/kind-version`, `justfile` | M1 |
| Helm | `v4.3.3` | `platform/local/helm-version`, read by the justfile and CI | M1 |
| kubeconform | `v0.8.0` | `platform/local/kubeconform-version`, read by the justfile and CI | M1 |
| vhs | `v0.12.1`, records the README demo; not part of the platform | `docs/assets/demo.tape` | M1 |
| just (CI) | `1.59.0` | `just-version` in `.github/workflows/` | M1 |
| CRD schemas for kubeconform | [datreeio/CRDs-catalog](https://github.com/datreeio/CRDs-catalog) at commit `c8d113b` | `justfile` (`crd_schemas`) | M1 |
| Argo CD | chart `argo-cd` 10.20.9 (Argo CD v3.6.6); `quay.io/argoproj/argocd` and the chart's Redis image by digest | `justfile`, `platform/gitops/root/templates/apps/argocd.yaml`, `platform/gitops/bootstrap/argocd-values.yaml` | M1 |
| agentgateway | charts `agentgateway` and `agentgateway-crds` v1.8.1 from `ghcr.io/agentgateway/charts`; controller and proxy images by digest | `platform/gitops/root/templates/apps/agentgateway*.yaml`, `platform/gitops/components/agentgateway/values.yaml` | M1 |
| Gateway API CRDs | `v1.7.0`, standard channel | `platform/gitops/root/templates/apps/gateway-api-crds.yaml` | M1 |
| Gateway API Inference Extension CRDs | `v1.6.2` | `platform/gitops/root/templates/apps/gateway-api-crds.yaml` | M1 |
| llm-d router (endpoint picker) | chart `llm-d-router-gateway` v1.1.0 from `ghcr.io/llm-d/charts`; `ghcr.io/llm-d/llm-d-router-endpoint-picker` v1.1.0 by digest | `platform/gitops/root/templates/apps/inference-router.yaml`, `platform/gitops/components/inference-router/values.yaml` | M1 |
| llm-d-inference-sim | `v1.2.0` by digest | `platform/gitops/components/inference-sim/deployment.yaml` | M1 |
| Grafana Alloy / k8s-monitoring chart | chart `k8s-monitoring` 4.6.4 (alloy-operator 0.11.0); `grafana/alloy` v1.23.0, `grafana/alloy-operator` 1.17.0 and `kube-state-metrics` v2.21.0 by digest | `platform/gitops/root/templates/apps/observability.yaml`, `platform/gitops/components/observability/values.yaml` | M1 |
| grafana-operator | chart `grafana-operator` 5.26.0 from `ghcr.io/grafana/helm-charts`; `ghcr.io/grafana/grafana-operator` v5.26.0 by digest | `platform/gitops/root/templates/apps/grafana-operator.yaml`, `platform/gitops/components/grafana-operator/values.yaml` | M1 |
| BusyBox (tenant placeholder workloads) | `public.ecr.aws/docker/library/busybox:1.38.0` by digest; the Docker official image from ECR Public, which has no Docker Hub pull limit | `platform/gitops/components/tenant-placeholders/base/deployment.yaml` | M1 |
| OpenTelemetry GenAI semantic conventions | [semantic-conventions-genai](https://github.com/open-telemetry/semantic-conventions-genai) `v0.1.0` at commit `d0e74ba` | `docs/observability.md` | M1 |
| OpenTelemetry Demo | | `workloads/shop` | M2 |
| EKS / Kubernetes | | `platform/infra/terraform` | M3 |
| Karpenter | | `platform/infra/terraform` | M3 |
| NVIDIA GPU Operator | | `platform/gitops` | M3 |
| vLLM | | `platform/gitops` | M3 |
| Default model and revision | | `platform/gitops` | M3 |
| KEDA | | `platform/gitops` | M3 |
| GuideLLM | | `workloads/load` | M3 |
| Grafana MCP server | | `platform/gitops` | M4 |
| Kubernetes MCP server | | `platform/gitops` | M4 |
| Chaos Mesh | | `platform/gitops` | M4 |
| Pydantic AI | | `workloads/triage-agent` | M4 |
| HolmesGPT | | `platform/gitops` | M4 |
| CloudNativePG / pgvector | | `platform/gitops` | M5 |
| pydantic-evals | | `evals` | M5 |
| o11y-bench | | `evals` | M5 |
