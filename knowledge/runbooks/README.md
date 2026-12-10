# Runbooks

One runbook per component that appears in a scenario: gateway, inference pool and endpoint picker, vLLM, GPU nodes, external providers, MCP servers, and the shop services involved. Written in M5.

Template:

```markdown
---
kind: runbook
component: <component>
---

# <Component>

## What it does
## How it fails (failure modes and their symptoms)
## Signals to check (metrics, logs, traces, events, with example queries)
## Safe first actions for on-call
```
