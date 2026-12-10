# ADR-0005: Qwen3.5-9B in FP8 as the default self-hosted model, an EU provider as failover

- Status: proposed (to be accepted or replaced after the M3 benchmark)
- Deciders: Kade maintainers

## Context and problem statement

The self-hosted model must call tools reliably (the agents depend on it), fit on one NVIDIA L4 with 24 GB of memory while leaving room for the KV cache, and be well supported by vLLM. Which model, and what backs it up?

## Decision drivers

- Tool-calling quality for multi-step agents.
- Fits in 24 GB with enough KV cache for several concurrent requests.
- Official vLLM support and a known-good serving configuration.
- Permissive license.
- A credible answer for European customers who care about where their data goes.

## Considered options

1. Qwen3.5-9B quantised to FP8
2. Qwen3.5-9B in BF16
3. Qwen3.5-4B
4. An open-weight Mistral model
5. A larger model (around 27B) at 4-bit

## Decision outcome

Proposed: **Qwen3.5-9B in FP8**, served with the configuration from the [vLLM recipe](https://recipes.vllm.ai/Qwen/Qwen3.5-9B) (tool calling enabled, `qwen3_coder` tool parser, reasoning parser), with the KV cache kept in BF16. **An EU-based provider's API** is the failover route for interactive tenants, and a frontier model behind the gateway is used only as the eval judge.

- In BF16 the weights take about 19 GB ([size reference](https://huggingface.co/confamnode/Qwen3.5-9B-quantized.w4a16)), leaving little KV cache on a 24 GB card; FP8 roughly halves the weights. The L4 (Ada generation) supports FP8.
- Community reports show FP8 KV-cache problems with Qwen3.5's hybrid attention ([example](https://huggingface.co/ig1/Qwen3.5-9B-NVFP4)) and tool-call parsing issues in some vLLM versions; pin the vLLM version and test tool calls before accepting.
- The vLLM recipe uses `--trust-remote-code`; record the exact model revision and remove the flag if the pinned vLLM version supports the architecture natively.

### Consequences

- Good: strong tool calling at a size that fits the hardware; Apache 2.0 license.
- Bad: European banks may prefer European model vendors. Mitigated by the EU provider route and by benchmarking an open-weight Mistral model as the alternative.

### Confirmation

The M3 benchmark measures, on the L4: tool-call success on a fixed set of agent tasks, TTFT and inter-token latency at several concurrency levels, maximum concurrency before queueing, and cost per million tokens. The ADR becomes accepted if tool-call success and latency meet the interactive SLO; otherwise it is replaced.

### If this turns out to be wrong

Fall back to Qwen3.5-4B for headroom, or to an open-weight Mistral model, using the same gateway route name so no client changes.

## More information

- [Qwen3.5-9B model card](https://huggingface.co/Qwen/Qwen3.5-9B)
- [vLLM recipe for Qwen3.5-9B](https://recipes.vllm.ai/Qwen/Qwen3.5-9B)
