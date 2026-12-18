#!/usr/bin/env bash
# Check the tools that local mode needs. Run by `just doctor`, which sets the pinned versions.
set -euo pipefail

: "${KADE_KIND_VERSION:?}" "${KADE_HELM_VERSION:?}"

fail=0
for tool in docker kind kubectl helm; do
  if ! command -v "$tool" >/dev/null; then
    echo "missing: $tool (see platform/local/README.md)"
    fail=1
  fi
done
[ "$fail" -eq 0 ] || exit 1
if ! docker info >/dev/null 2>&1; then
  echo "Docker is installed but not running. Start Docker Desktop, OrbStack or colima."
  exit 1
fi
installed=$(kind version | awk '{print $2}')
if [ "$installed" != "$KADE_KIND_VERSION" ]; then
  echo "warning: kind $installed is installed, Kade is tested with $KADE_KIND_VERSION"
fi
helm_installed=$(helm version --template '{{ .Version }}')
if [ "$helm_installed" != "$KADE_HELM_VERSION" ]; then
  echo "warning: helm $helm_installed is installed, Kade is tested with $KADE_HELM_VERSION"
fi
mem_gib=$(( $(docker info --format '{{.MemTotal}}') / 1024 / 1024 / 1024 ))
if [ "$mem_gib" -lt 8 ]; then
  echo "warning: Docker has ${mem_gib} GiB of memory; 8 GiB or more is recommended"
fi
echo "ok: docker (${mem_gib} GiB), kind $installed, helm $helm_installed, kubectl $(kubectl version --client -o json | sed -n 's/.*"gitVersion": "\(v[^"]*\)".*/\1/p' | head -1)"
