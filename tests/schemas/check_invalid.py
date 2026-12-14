"""Check that each schema rejects its invalid fixtures, and for the stated reason.

Fixtures live in tests/schemas/invalid/<schema>/*.yaml. The first line of each
fixture is `# expect: <text>`, and some validation error must contain <text>.
"""

import sys
from pathlib import Path

from jsonschema import Draft202012Validator
from referencing import Registry, Resource
from ruamel.yaml import YAML

ROOT = Path(__file__).resolve().parents[2]
SCHEMAS = {
    "tenant": ROOT / "tenants/schema/tenant.schema.json",
    "incident": ROOT / "evals/schema/incident.schema.json",
    "scenario": ROOT / "chaos/schema/scenario.schema.json",
}
yaml = YAML(typ="safe")


def load_schema(uri: str) -> Resource:
    return Resource.from_contents(yaml.load(Path(uri.removeprefix("file://"))))


def errors(validator: Draft202012Validator, instance) -> list[str]:
    found, stack = [], list(validator.iter_errors(instance))
    while stack:
        error = stack.pop()
        found.append(f"{error.json_path}: {error.message}")
        stack.extend(error.context or [])
    return found


def main() -> int:
    registry = Registry(retrieve=load_schema)
    failures = 0
    for name, path in SCHEMAS.items():
        schema = {**yaml.load(path), "$id": path.as_uri()}
        validator = Draft202012Validator(schema, registry=registry)
        fixtures = sorted((ROOT / "tests/schemas/invalid" / name).glob("*.yaml"))
        if not fixtures:
            print(f"FAIL {name}: no invalid fixtures")
            failures += 1
        for fixture in fixtures:
            first = fixture.read_text().splitlines()[0]
            if not first.startswith("# expect: "):
                print(f"FAIL {fixture.relative_to(ROOT)}: first line must be '# expect: <text>'")
                failures += 1
                continue
            expected = first.removeprefix("# expect: ")
            found = errors(validator, yaml.load(fixture))
            if not any(expected in e for e in found):
                print(f"FAIL {fixture.relative_to(ROOT)}: expected an error containing {expected!r}, got {found or 'none'}")
                failures += 1
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
