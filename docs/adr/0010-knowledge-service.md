# ADR-0010: Read-only MCP servers for tools; knowledge-mcp over PostgreSQL and pgvector

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

The SRE agents need tools to query metrics, logs, traces and Kubernetes state, and a knowledge base of runbooks and past postmortems (retrieval-augmented generation). Which tools, built or reused, and which vector store?

## Decision drivers

- Reuse official MCP servers; build only what is missing.
- Read-only by construction (see [security.md](../security.md)).
- Retrieval quality is measurable (RAG ablation in the evals).
- Low operational load.

## Considered options

Tools:

1. Official MCP servers: Grafana, Tempo, Kubernetes
2. Custom tools written in the agent

Knowledge store:

1. PostgreSQL with pgvector, run by CloudNativePG, behind a small `knowledge-mcp` server
2. Qdrant
3. OpenSearch
4. A managed knowledge-base service

## Decision outcome

Tools: **official MCP servers in read-only mode**: the [Grafana MCP server](https://github.com/grafana/mcp-grafana) (read-only mode, viewer service account, only the needed tool categories enabled), the [Tempo MCP server](https://grafana.com/docs/tempo/latest/api_docs/mcp-server/) for TraceQL, and the [Kubernetes MCP server](https://github.com/containers/kubernetes-mcp-server) with `--read-only` and the `view` role. All are reached through the gateway's MCP federation with per-tenant allowlists.

Knowledge: **`knowledge-mcp`**, a small FastMCP server over **PostgreSQL with pgvector**, run by **CloudNativePG**. It ingests Markdown runbooks and reviewed postmortems from `knowledge/`, chunks them, and serves filtered retrieval. The embedding model is small and runs on CPU or behind the gateway; the exact model is chosen in M5 and recorded here.

### Consequences

- Good: almost no tool code; tools behave the same for `triage-agent` and HolmesGPT.
- Good: pgvector keeps the store in plain SQL, which is common in job descriptions and easy to inspect.
- Bad: tool output size can blow up context windows; limit result sizes and enable only needed tool categories.
- Bad: retrieval quality depends on chunking and runbook quality; measured by the RAG ablation.

### Confirmation

The `security-log-injection` scenario shows no write attempts; the RAG ablation in the eval report shows the effect of `knowledge-mcp`.

### If this turns out to be wrong

Replace pgvector with Qdrant behind the same `knowledge-mcp` interface; agents do not change.

## More information

- [pgvector](https://github.com/pgvector/pgvector)
- [CloudNativePG](https://cloudnative-pg.io)
