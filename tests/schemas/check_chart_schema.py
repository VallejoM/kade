"""Check that the tenant chart's values.schema.json is the tenant schema, opened up for the chart's own values.

Helm validates values against values.schema.json when Argo CD renders a tenant, but it cannot follow a $ref
outside the chart, so the chart keeps a generated copy. Run with --write to regenerate it.
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tenants/schema/tenant.schema.json"
TARGET = ROOT / "platform/charts/tenant/values.schema.json"

schema = json.loads(SOURCE.read_text())
schema.pop("$id", None)
# The chart's values.yaml adds gateway, observability and inference next to the tenant file's keys.
schema.pop("additionalProperties", None)
expected = json.dumps(schema, indent=2) + "\n"

if "--write" in sys.argv:
    TARGET.write_text(expected)
elif not TARGET.exists() or TARGET.read_text() != expected:
    print(f"{TARGET.relative_to(ROOT)} is out of date: run python {Path(__file__).relative_to(ROOT)} --write")
    sys.exit(1)
