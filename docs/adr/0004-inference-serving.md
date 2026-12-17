# ADR-0004: vLLM behind a Gateway API InferencePool with the llm-d router, scaled by KEDA

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

Kade serves an open-weight model on its own GPU. Requests must be routed to model server pods in a way that understands LLM load, the deployment must scale with demand and down to zero when idle, and the whole path must be observable. How do we serve and route?

## Decision drivers

- Inference-aware routing (queue depth, KV cache) instead of round robin.
- Standard Kubernetes APIs rather than a vendor-specific router.
- Scale to zero on a personal budget; measurable cold start.
- Work without a GPU in local mode and in CI.
- Rich metrics and tracing.

## Considered options

1. vLLM behind an InferencePool (Gateway API Inference Extension) with the llm-d router as endpoint picker
2. vLLM behind a plain Kubernetes Service
3. vLLM production-stack with its own router
4. KServe
5. The full llm-d stack with prefill/decode disaggregation

## Decision outcome

Chosen option: **vLLM behind an InferencePool with the llm-d router as endpoint picker**, autoscaled by **KEDA** on `vllm:num_requests_waiting` with a minimum of zero replicas. In local mode, [`llm-d-inference-sim`](https://github.com/llm-d/llm-d-inference-sim) replaces vLLM.

- An InferencePool "references an endpoint picker" instead of round robin ([Red Hat](https://developers.redhat.com/articles/2026/03/24/run-model-service-multiple-llms-openshift)); agentgateway documents exactly this pattern with the [llm-d router](https://agentgateway.dev/docs/kubernetes/1.1.x/documentation/inference/).
- The simulator mimics vLLM's API and a subset of its Prometheus metrics without a GPU, which makes local mode and multi-replica routing demos possible.
- Model weights are stored in S3 and loaded with Run:ai Model Streamer, as in the [AWS guide](https://docs.aws.amazon.com/eks/latest/userguide/ml-inference-load-serve-model.html), to shorten cold starts.
- GPU enablement uses the NVIDIA GPU Operator for the device plugin and the DCGM exporter. Whether its driver component is enabled depends on the EKS AMI chosen in M3 (accelerated AMIs ship the driver).

### Consequences

- Good: the routing layer is a Kubernetes standard, implemented by several gateways.
- Good: the same manifests work with the simulator and with vLLM.
- Bad: with one GPU there is one replica, so smart routing has nothing to choose between. Routing behaviour is demonstrated with simulator replicas; the GPU is used for performance and cost.
- Bad: scale to zero means cold starts of minutes (node, image, weights). This is measured and shown, not hidden; demos pre-warm.

### Confirmation

- Local mode: two simulator replicas behind the pool; routing decisions visible in telemetry.
- Cloud mode: KEDA scales vLLM from zero on the first request and back to zero when idle; cold start breakdown documented.

### If this turns out to be wrong

Use a plain Service in front of vLLM and keep KEDA; routing quality drops but nothing else changes. If the endpoint picker is the problem, the pool's failure mode can be set to fail open.

## What M1 changed

M1 ran the routing half of this decision with the simulator. The serving half (vLLM, KEDA, GPU) starts in M3.

| Finding | Consequence |
| --- | --- |
| At zero replicas `vllm:num_requests_waiting` does not exist, so KEDA on that metric can never wake vLLM | Proposed: scale from zero on the endpoint picker's flow-control queue ([ADR-0017](0017-scale-from-zero.md)); to confirm in M3 |
| Every chat completion went to the `kade-default` pool, whatever model the client named | Proposed: route by model name with `AgentgatewayModel` ([ADR-0016](0016-model-routing.md)), issue #10 |
| The endpoint picker exports over a thousand series | Allowlist in Alloy ([observability](../observability.md#cardinality-and-volume-budget)) |
| The simulator's context is 1024 tokens and it sends streamed usage only when asked | The smoke test sizes prompts below 1024 tokens and uses the second fact to prove the gateway adds `include_usage` |

## Pros and cons of the options

### InferencePool with the llm-d router

- Good: queue- and cache-aware routing; standard API; supported by agentgateway.
- Bad: young APIs that still change between versions.

### Plain Service

- Good: simplest.
- Bad: round robin ignores LLM load; teaches nothing AI platform roles ask about.

### vLLM production-stack router

- Good: purpose-built, ships Grafana dashboards.
- Bad: its own router instead of the Kubernetes standard.

### KServe

- Good: mature model-serving platform.
- Bad: large surface for one maintainer; overlaps with the gateway.

### Full llm-d with disaggregation

- Good: state of the art for large deployments.
- Bad: needs multiple GPUs; a non-goal for v1. Kade reuses llm-d's router and well-lit path defaults only.

## More information

- The scaling signal is replaced by [ADR-0017](0017-scale-from-zero.md) (proposed): at zero replicas `vllm:num_requests_waiting` does not exist.

- [Gateway API Inference Extension](https://gateway-api-inference-extension.sigs.k8s.io)
- [llm-d optimized baseline guide](https://github.com/llm-d/llm-d/tree/main/guides/optimized-baseline) (formerly "intelligent inference scheduling")
- [KEDA](https://keda.sh)
