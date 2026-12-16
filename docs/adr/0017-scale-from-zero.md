# ADR-0017: Wake vLLM from zero on the endpoint picker's flow-control queue

- Status: proposed
- Deciders: Kade maintainers

## Context and problem statement

[ADR-0004](0004-inference-serving.md) scales vLLM with KEDA on `vllm:num_requests_waiting`, down to zero replicas. That metric is exported by vLLM pods. At zero replicas there is no pod, so the metric does not exist, KEDA never activates and vLLM never wakes up. Meanwhile the gateway has no endpoint and answers 503, while a cold start (node, image, weights) takes minutes. Which signal wakes vLLM from zero, and what does the client get while it starts?

## Decision drivers

- The signal must exist when no model server exists.
- A request that arrives at zero should wait for the cold start or get a clear, retryable answer; not a silent 503.
- No new component if the router already has the signal.
- Measurable: the cold start breakdown is a G2 deliverable.

## Considered options

1. EPP flow control: the endpoint picker queues requests while the pool is empty, and KEDA activates on `llm_d_epp_flow_control_queue_size`
2. Gateway request metrics: KEDA activates on the request rate to the `kade-default` route
3. KEDA HTTP add-on as an interceptor in front of the pool
4. No scale to zero: minimum one replica, scale the GPU node to zero by schedule

## Decision outcome

Chosen option: **EPP flow control**, because it is the only option where the same component holds the request and exposes the demand, and llm-d documents it as the scale-from-zero path.

- Enable the `flowControl` feature gate in the `EndpointPickerConfig` of the llm-d router (present in v1.1.0, the pinned version).
- KEDA `ScaledObject` on the vLLM Deployment: `minReplicaCount: 0`, activation on `llm_d_epp_flow_control_queue_size > 0`, scale on queue size per replica. `vllm:num_requests_waiting` stays as a dashboard signal, not the scaler.
- Request TTL in flow control longer than the measured cold start, and the gateway route timeout longer than the TTL. Otherwise the client gets 503 `rejected-no-endpoints` when the TTL expires with the pool still empty.
- The pool's `failureMode` stays `FailOpen` for the EPP-down scenario. With the EPP down there is no queue, so scale from zero does not work then; that is part of `platform-epp-down`.

This ADR replaces only the scaling signal in ADR-0004. The rest of ADR-0004 stands.

### Consequences

- Good: no new component; the signal reflects real demand at the router, including at zero.
- Good: one more lesson G2 can show: queueing at the router versus queueing in vLLM.
- Bad: KEDA reads Prometheus. Kade has no in-cluster Prometheus; the metrics go to Grafana Cloud through Alloy. Activation then waits for the scrape interval plus remote-write delay. Measure it; if it adds more than about a minute, see below.
- Bad: queues are in memory. An EPP restart drops waiting requests.
- Bad: flow control is behind a feature gate and may change between llm-d releases.
- Open: how this interacts with failover to `kade-eu` ([ADR-0016](0016-model-routing.md)). A request held by flow control never looks like a failure to the gateway, so it waits instead of failing over. Waiting is right for tenants that must stay self-hosted; failing over is right for interactive tenants. The spike measures both before choosing.

### Confirmation

Spike before M3, in local mode with the simulator:

1. Enable flow control, scale the simulator to zero, send one request: it waits instead of returning 503.
2. Scale the simulator to one by hand: the waiting request completes. Record the gateway status code and latency.
3. Let the TTL expire with the pool at zero: record what the client receives (expected 503 `rejected-no-endpoints`).
4. Check that `llm_d_epp_flow_control_queue_size` is scraped and reaches Grafana Cloud; record the delay from first request to the sample being queryable.

In M3, with KEDA and vLLM on the GPU node: cold start split into node, image, weights and first token.

### If this turns out to be wrong

If activation through Grafana Cloud is too slow, run KEDA's Prometheus scaler against a small in-cluster Prometheus that only scrapes the EPP (a new component, ADR needed). If flow control does not hold requests with agentgateway, fall back to option 4: one replica while a demo session runs, and the GPU node pool scaled to zero between sessions by Terraform. Cost: no scale to zero demo, the rest of G2 stays.

## Pros and cons of the options

### EPP flow control

- Good: holds requests and exposes queue size; documented by llm-d for scale from zero with KEDA.
- Bad: feature-gated; in-memory queue.

### Gateway request metrics

- Good: the gateway always sees the request.
- Bad: the gateway still answers 503 at once, so the first requests fail. Wakes the pool but does not hold traffic.

### KEDA HTTP add-on

- Good: built for HTTP scale from zero.
- Bad: one more proxy in the data path, in front of or behind the gateway, and it bypasses the endpoint picker's routing.

### Minimum one replica

- Good: simplest; no cold start for users.
- Bad: a GPU node runs all session long; loses the scale-from-zero part of G2.

## More information

- [llm-d: scale on queue depth and saturation with KEDA](https://llm-d.ai/docs/operations/autoscaling/keda-epp)
- [llm-d: scale from zero with KEDA](https://llm-d.ai/docs/operations/startup/fast-model-actuation-keda)
- [llm-d flow control](https://github.com/llm-d/llm-d/blob/main/docs/architecture/router/flow-control.md)
