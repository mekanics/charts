#!/usr/bin/env bash
# Renders the paperless Deployment and checks which volume the import folder is on.
# Mounting the wrong one still installs and runs; files are just never imported.
# Needs helm and yq v4.
set -euo pipefail

source="$(cd "$(dirname "$0")/.." && pwd)"
chart="$(mktemp -d)"
trap 'rm -rf "$chart"' EXIT

# CI runs this on every pull request, but only downloads the redis subchart when
# paperless changed. helm refuses to render without it, so render a copy that
# does not ask for it; the Deployment does not depend on it.
cp -R "$source/templates" "$source/values.yaml" "$chart/"
yq 'del(.dependencies)' "$source/Chart.yaml" >"$chart/Chart.yaml"

check() {
  local label="$1" expect="$2"
  shift 2
  local manifest mount
  manifest="$(helm template consume-test "$chart" --show-only templates/deployment.yaml \
    --set secretKey.value=ci-only-not-a-secret \
    --set persistence.storage.enabled=true \
    --set persistence.storage.existingClaim=documents \
    --set persistence.consume.enabled=true "$@")"
  mount="$(yq '.spec.template.spec as $pod
    | $pod.containers[0].volumeMounts[]
    | select(.mountPath == "/usr/src/paperless/consume")
    | .name as $volume
    | ($pod.volumes[] | select(.name == $volume) | .persistentVolumeClaim.claimName)
      + "/" + (.subPath // "")' <<<"$manifest")"
  if [ "$mount" != "$expect" ]; then
    echo "$label: import folder is on '$mount', expected '$expect'" >&2
    exit 1
  fi
  echo "$label: import folder is on '$mount'"
}

check 'without a claim' documents/consume
check 'with a claim' inbox/ --set persistence.consume.existingClaim=inbox
