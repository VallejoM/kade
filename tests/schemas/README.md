# Schema tests

Validation in pre-commit proves that the real files are valid. It does not prove that a schema rejects anything. These fixtures do: each file under `invalid/<schema>/` breaks one rule, and [`check_invalid.py`](check_invalid.py) fails if the schema accepts it.

The first line of a fixture names the expected error:

```yaml
# expect: 'gpt-4o' is not one of
```

The check passes only if some validation error contains that text. Without it, a fixture could fail for an unrelated reason, such as a typo, and still look like a passing test.

| Schema | Fixtures |
| --- | --- |
| [`tenants/schema/tenant.schema.json`](../../tenants/schema/tenant.schema.json) | [`invalid/tenant/`](invalid/tenant/) |
| [`evals/schema/incident.schema.json`](../../evals/schema/incident.schema.json) | [`invalid/incident/`](invalid/incident/) |
| [`chaos/schema/scenario.schema.json`](../../chaos/schema/scenario.schema.json) | [`invalid/scenario/`](invalid/scenario/) |

Add a fixture when a schema gains a rule. Run the check with `just lint` or `pre-commit run schemas-reject-invalid-fixtures --all-files`.
