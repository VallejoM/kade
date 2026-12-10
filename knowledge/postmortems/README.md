# Postmortems

Blameless postmortems of injected incidents. Drafted by the eval harness after a correct verdict, reviewed and merged by a human. Excluded from retrieval when their own scenario is evaluated.

Template:

```markdown
---
kind: postmortem
component: <component>
scenario_id: <scenario>
incident_id: <incident>
---

# <Title>

## Summary
## Timeline
## Root cause
## Detection (which alert, which signals)
## Impact (tenants, latency, cost)
## What went well, what did not
## Follow-ups
```
