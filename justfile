# Kade command runner. Run `just` to list commands.

set shell := ["bash", "-euo", "pipefail", "-c"]

# List available commands
default:
    @just --list

# Install the pre-commit hooks
setup:
    pre-commit install

# Run every check that CI runs
lint:
    pre-commit run --all-files

# Validate tenant files against the schema
validate-tenants:
    pre-commit run check-jsonschema --all-files

# Local mode: create the kind cluster and deploy the platform (milestone M1)
up:
    @echo "Not implemented yet: milestone M1. See docs/roadmap.md." && exit 1

# Local mode: delete the kind cluster (milestone M1)
down:
    @echo "Not implemented yet: milestone M1. See docs/roadmap.md." && exit 1

# Cloud mode: create EKS with a spot GPU and deploy the platform (milestone M3)
cloud-up:
    @echo "Not implemented yet: milestone M3. See docs/roadmap.md." && exit 1

# Cloud mode: destroy everything (milestone M3)
cloud-down:
    @echo "Not implemented yet: milestone M3. See docs/roadmap.md." && exit 1

# Run a chaos scenario end to end: label, inject, investigate, score (milestone M4)
chaos scenario:
    @echo "Not implemented yet: milestone M4 ({{ scenario }}). See docs/roadmap.md." && exit 1

# Run the eval suite and regenerate the report (milestone M5)
eval:
    @echo "Not implemented yet: milestone M5. See docs/roadmap.md." && exit 1
