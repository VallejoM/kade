# knowledge-mcp

An MCP server that retrieves runbooks and reviewed postmortems for the agents ([ADR-0010](../../docs/adr/0010-knowledge-service.md)).

- Milestone: M5
- Reuses: FastMCP, PostgreSQL with [pgvector](https://github.com/pgvector/pgvector) run by [CloudNativePG](https://cloudnative-pg.io)
- Builds: ingestion and retrieval

## Tools

| Tool | Purpose |
| --- | --- |
| `search_knowledge(query, component?, kind?, k?)` | Semantic search over chunks, filtered by component and by kind (`runbook` or `postmortem`) |
| `get_document(id)` | Full text of one runbook or postmortem |

## Behaviour

- Ingests Markdown from [`knowledge/`](../../knowledge/README.md) on each sync; chunks by heading.
- Read-only database role at query time.
- Supports an exclusion list so evals can run leave-one-out (the postmortem of the scenario under test is hidden).
- Emits MCP server spans, embedding spans and database spans over OTLP.

## Done when

The RAG ablation in the eval report can be produced by toggling this server on and off for the `sre` tenant.
