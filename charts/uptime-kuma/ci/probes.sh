#!/usr/bin/env bash
# Renders the uptime-kuma Deployment and checks that all three probes are there.
# Probes come from values, so dropping the values key would remove them silently
# and every install would still pass.
set -euo pipefail

chart="$(cd "$(dirname "$0")/.." && pwd)"
manifest="$(helm template probe-test "$chart" --show-only templates/deployment.yaml)"

for probe in liveness readiness startup; do
  if ! grep -q "^          ${probe}Probe:\$" <<<"$manifest"; then
    echo "missing ${probe}Probe" >&2
    exit 1
  fi
  echo "${probe}Probe present"
done
