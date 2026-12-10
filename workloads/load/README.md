# Load tenant: GuideLLM

Synthetic traffic for benchmarks, capacity tests and the KV-cache saturation scenario, using [GuideLLM](https://github.com/vllm-project/guidellm).

- Milestone: M3
- Reuses: GuideLLM container image and its synthetic and dataset-based profiles
- Builds: Kubernetes Job templates and load profiles

## Profiles

| Profile | Use |
| --- | --- |
| `sweep` | Benchmark: find throughput and latency across request rates |
| `steady-interactive` | Background traffic that looks like chat: short prompts, moderate outputs |
| `burst-batch` | Saturation scenario: many long prompts at once from a batch tenant |

## Done when

The M3 benchmark (TTFT, inter-token latency, throughput, cost per million tokens) can be reproduced with one command, and results are stored next to the profile that produced them.
