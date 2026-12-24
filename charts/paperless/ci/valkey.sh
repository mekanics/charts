#!/usr/bin/env bash
# Checks which broker paperless gets: the built-in Valkey, or only the user's own
# when that is disabled. Also checks that settings of the Redis subchart removed
# in 1.0.0 are refused.
# Needs helm and yq v4.
set -euo pipefail

chart="$(cd "$(dirname "$0")/.." && pwd)"

render() {
  helm template broker-test "$chart" --set secretKey.value=ci-only-not-a-secret "$@"
}

check() {
  local label="$1" expect="$2"
  shift 2
  local found
  # Every PAPERLESS_REDIS counts: with duplicates, the last one wins.
  found="$(render --show-only templates/deployment.yaml "$@" |
    yq '.spec.template.spec
      | ([.initContainers[].name]
        + [.containers[0].env[] | select(.name == "PAPERLESS_REDIS") | .value])
      | join(" ")')"
  if [ "$found" != "$expect" ]; then
    echo "$label: got '$found', expected '$expect'" >&2
    exit 1
  fi
  echo "$label: $found"
}

check 'built-in valkey' 'valkey redis://127.0.0.1:6379'
check 'external broker' 'redis://external:6379' --set valkey.enabled=false \
  --set 'env[0].name=PAPERLESS_REDIS' --set 'env[0].value=redis://external:6379'

# Ignored settings would go unnoticed, so the chart has to refuse them.
if output="$(render --set redis.enabled=false 2>&1)"; then
  echo "old redis settings: accepted, but they no longer do anything" >&2
  exit 1
fi
if ! grep -q 'set valkey.enabled to false' <<<"$output"; then
  echo "old redis settings: refused without saying what to do: $output" >&2
  exit 1
fi
echo "old redis settings: refused with instructions"
