# Prior art

Kade reuses much and claims little. This page lists related projects and research, and states plainly what Kade adds.

## Related projects

| Project | What it does | Relation to Kade |
| --- | --- | --- |
| [o11y-bench](https://github.com/grafana/o11y-bench) (Grafana Labs) | Open benchmark that runs agents against a real Grafana stack with synthetic metrics, logs and traces, through the Grafana MCP server; tasks and grading are open source | Complementary. o11y-bench uses synthetic telemetry and fixed tasks; Kade uses live incidents on a running AI platform. Kade reports an o11y-bench score for its own agent. |
| [HolmesGPT](https://github.com/robusta-dev/holmesgpt) (CNCF Sandbox) | Open-source AI agent for investigating incidents, with many data-source toolsets and MCP support | Baseline. Runs on Kade as a tenant workload and is evaluated with the same incidents. |
| [k8sgpt](https://k8sgpt.ai) (CNCF Sandbox) | Scans Kubernetes clusters and explains problems with an LLM | Adjacent. Diagnoses cluster state rather than investigating telemetry-driven incidents. |
| [OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo) 3.x | Microservice shop with an instrumented LangGraph agent, MCP server, chatbot and feature-flag failures | Reused as the product tenant. |
| [AI on EKS](https://github.com/awslabs/ai-on-eks) (AWS Labs) | Blueprints for AI/ML infrastructure on EKS, including Karpenter GPU NodePools and inference charts | Reused for the cloud infrastructure. |
| [llm-d](https://llm-d.ai) | Kubernetes-native distributed inference with well-lit paths and an inference scheduler | Router and defaults reused; disaggregation out of scope. |
| [vLLM production-stack](https://github.com/vllm-project/production-stack) | Reference stack for vLLM on Kubernetes with its own router and dashboards | Alternative considered in ADR-0004; dashboards are a reference. |
| Grafana dashboard [25620](https://grafana.com/grafana/dashboards/25620-vllm-serving-overview-tested-gpu-free/) and its simulation rig | A simulated vLLM fleet with GPU and LLM observability, no GPU needed | Close to Kade's local mode; dashboards reused as a starting point. |
| [chatwoot/faultline](https://github.com/chatwoot/faultline) | Open-source AI agent for infrastructure debugging | Another AI SRE agent; candidate for a later comparison. |
| Commercial AI SRE assistants (for example in Grafana Cloud, Datadog) | Managed investigation agents | Out of scope; Kade's method could evaluate them in principle. |

## Research

- **AIOpsLab** (Microsoft Research, MLSys 2025) and **ITBench** (IBM Research) evaluate AI agents on incidents injected into Kubernetes environments, with known ground truth. Kade follows the same principle.

## What Kade adds

1. **The AI platform is the system under test.** Incidents happen in the gateway, the inference pool, the GPU node and the AI-powered product, not only in classic microservices.
2. **OpenTelemetry end to end.** Labels, investigations and scores are telemetry, linked by trace, following the GenAI semantic conventions.
3. **Evaluation as a delivery gate.** Agent and model changes are blocked in CI when accuracy drops.
4. **A reproducible reference platform.** Every component is open source and every decision is documented, so others can rebuild it and challenge it.

## Name check

The first working name, Kraan, is already used by [fidelity/kraan](https://github.com/fidelity/kraan), a Kubernetes controller. No prominent repository named Kade was found on GitHub.
