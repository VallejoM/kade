# Security

Kade is a lab, not a production system, but it is built the way a production AI platform should be, because the security design is part of what it demonstrates. To report a vulnerability, see [SECURITY.md](../SECURITY.md).

## Scope and assumptions

- Public repository; no real customer data; synthetic shop data only.
- One maintainer with administrative access to the cloud account and the cluster.
- Tenants are cooperative but must not be able to exceed their limits or bypass the gateway by accident.
- The SRE agent reads untrusted data (logs, span attributes, event messages) and must be safe even if that data contains instructions.

## Assets

| Asset | Why it matters |
| --- | --- |
| Model provider API keys | Direct financial cost if leaked |
| AWS credentials and roles | Full account compromise, cost |
| Grafana Cloud tokens | Read access to all telemetry, including prompts |
| Telemetry content | Prompts and completions may contain sensitive data in a real deployment |
| Cluster control plane | Everything else |

## Trust boundaries

1. Tenant workloads to the gateway (tenant key).
2. Gateway to model providers and to MCP servers (gateway credentials, per-route).
3. MCP servers to their backends (Grafana viewer service account, Kubernetes `view` role, read-only database role).
4. CI to the cloud account (GitHub OIDC role, no static keys).
5. Telemetry to the agent (untrusted content crossing into a model's context).

## Threats and controls

| Threat | Control | Verified by |
| --- | --- | --- |
| A tenant bypasses the gateway and calls a provider directly | Default-deny egress NetworkPolicy in tenant namespaces; only the gateway namespace has provider egress | Smoke test: a probe pod in a tenant namespace reaches the gateway and nothing else (model servers, Kubernetes API, internet) |
| A workload outside the tenant namespaces calls the model servers directly, with no key, limit or telemetry | Ingress NetworkPolicy in `kade-inference`: only the gateway proxy, the namespace itself and the telemetry scrapes | Smoke test: a probe pod in a namespace without policies cannot reach a model server |
| A tenant key leaks | One key per tenant, stored with External Secrets, rotated by replacing the secret; gitleaks in pre-commit; GitHub secret scanning with push protection | Secret scanning enabled; rotation documented |
| One tenant exhausts shared capacity or budget | Token rate limits per minute and per hour, an hourly limit on external tokens, request priority in the inference pool | `platform-tenant-budget-exhausted` and `platform-kv-cache-saturation` scenarios |
| Prompt injection through telemetry | Read-only tools only; per-tenant tool allowlist; no write credentials anywhere on the agent's path; tool output marked as untrusted data in the system prompt; structured verdict validated against a schema | `security-log-injection` scenario; unsafe-actions metric must be 0 |
| Excessive agency | No write tools in v1; Kubernetes MCP server in `--read-only` mode with the `view` role; Grafana MCP server in read-only mode with a viewer account | Configuration tests; RBAC review |
| Sensitive data in prompts or telemetry | Content capture off by default for product tenants; PII masking rules at the gateway; redaction in Alloy; 14-day retention | Pipeline tests with sample PII |
| Software supply chain compromise | Container images pinned by digest; GitHub Actions pinned by commit SHA (Renovate); Python dependencies locked with hashes (uv); SBOMs and signatures for Kade's own images; OpenSSF Scorecard | Scorecard results; CI checks |
| Model supply chain | Weights only from the publisher's official repository, pinned by revision; safetensors format; `trust_remote_code` only when the serving recipe requires it, documented in ADR-0005 | Model revision recorded in components.md |
| Cloud credential theft from CI | GitHub OIDC to a narrowly scoped role; no long-lived keys; EKS Pod Identity per workload | IAM policy review |
| Denial of wallet | AWS Budgets alarms; nightly destroy workflow; a monthly spending limit set at each external provider ([ADR-0022](adr/0022-budget-windows.md)) | Alarm test in M0 |
| Misleading agent output | Verdict must cite evidence and give a confidence; accuracy is measured and published; the agent never acts on its own conclusions | Eval report |

## Supply chain lessons applied

In 2026 the LiteLLM package on PyPI was compromised twice: versions 1.82.7 and 1.82.8 in March, after an unpinned security scanner in the project's CI exposed its publishing token ([GitHub issue](https://github.com/BerriAI/litellm/issues/24518), [Snyk analysis](https://snyk.io/articles/poisoned-security-scanner-backdooring-litellm)), and version 1.107.0 in October ([BleepingComputer](https://bleepingcomputer.com/news/security/litellm-release-pipeline-hacked-to-distribute-info-stealer-malware)). The general lessons apply to every dependency in Kade, including the tools in its own CI: pin everything by digest or hash, keep CI tokens short-lived and scoped, and let automation propose upgrades instead of pulling the latest version implicitly.

## Regulatory context

Organisations deploying AI in the EU are moving toward record-keeping and traceability of AI system behaviour (for high-risk systems, the EU AI Act requires automatic logging of events). Kade's gateway audit trail and end-to-end traces show the technical pattern: every AI call is attributable to a tenant, a model and a purpose. This is a description of the pattern, not legal advice.
