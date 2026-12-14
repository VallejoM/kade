# Chaos scenarios

Each scenario injects one incident and declares, before injection, what the true root cause is and which evidence a good investigation should find. Method: [docs/evaluation.md](../docs/evaluation.md). Decision: [ADR-0008](../docs/adr/0008-evaluation-ground-truth.md).

- Milestone: M4 (five scenarios), M5 (at least ten)
- Reuses: [Chaos Mesh](https://chaos-mesh.org) fault CRDs, the OpenTelemetry Demo's flagd feature flags
- Builds: scenario files, the labeller and the runner behind `just chaos <scenario>`

## Scenario file

```yaml
apiVersion: kade/v1alpha1
kind: Scenario
metadata:
  name: <layer>-<short-name>
spec:
  layer: inference | gateway | infrastructure | shop | security
  description: One sentence
  preconditions: [...]
  label:            # copied into the incident record before injection
    expected:
      component: ...
      cause_class: ...
      evidence: [{type, match, description}]  # match is typed, see docs/evaluation.md
    severity: low | medium | high
  inject:
    injector: chaos-mesh | flagd | script
    manifest: {...} # or flag / script reference
  wait:
    alert: <alert name>
    timeoutSeconds: 600
  cleanup: [...]
```

Example: [`scenarios/platform-vllm-pod-kill.yaml`](scenarios/platform-vllm-pod-kill.yaml).

Scenario files are validated against [`schema/scenario.schema.json`](schema/scenario.schema.json) in pre-commit. `spec.label` reuses the `$defs` of the [incident schema](../evals/schema/incident.schema.json), so a scenario cannot declare a label that the incident record would reject. Each injector requires its own field: `manifest` for `chaos-mesh`, `flag` for `flagd`, `script` for `script`.

## Runner steps

1. Check preconditions.
2. Write the label into a new incident record with a fresh `incident_id`.
3. Inject, and record the exact injection time.
4. Wait for the alert and for the agent's verdict, or time out.
5. Clean up and verify recovery.
6. Hand the record to the scorer.
