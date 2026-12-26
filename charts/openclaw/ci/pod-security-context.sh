#!/usr/bin/env bash
# Renders the openclaw Deployment and checks fsGroup keeps its default,
# can be switched off with false, and accepts group id 0. Needs helm and
# yq v4.
set -euo pipefail

chart="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "$1: $2" >&2
  exit 1
}

render() {
  local out="$1"
  shift
  helm template psc-test "$chart" --show-only templates/deployment.yaml "$@" >"$out"
}

q() {
  yq -r ".spec.template.spec.securityContext | $2" "$1"
}

render "$tmp/default.yaml"
render "$tmp/no-fsgroup.yaml" -f "$chart/ci/no-fsgroup-values.yaml"
render "$tmp/gid-zero.yaml" -f "$chart/ci/no-fsgroup-values.yaml" --set podSecurityContext.fsGroup=0

# Compare JSON scalars so a quoted group id cannot pass as an integer.
got="$(q "$tmp/default.yaml" '.fsGroup | @json')"
[ "$got" = "1000" ] || fail default "fsGroup is '$got', want 1000"
echo "default: fsGroup is 1000"

for key in fsGroup fsGroupChangePolicy; do
  [ "$(q "$tmp/no-fsgroup.yaml" "has(\"$key\")")" = "false" ] ||
    fail no-fsgroup "$key is rendered with fsGroup: false"
done
got="$(q "$tmp/no-fsgroup.yaml" '.seccompProfile.type')"
[ "$got" = "RuntimeDefault" ] || fail no-fsgroup "seccompProfile.type is '$got', want RuntimeDefault"
echo "no-fsgroup: no fsGroup or fsGroupChangePolicy, seccompProfile kept"

got="$(q "$tmp/gid-zero.yaml" '.fsGroup | @json')"
[ "$got" = "0" ] || fail gid-zero "fsGroup is '$got', want 0"
got="$(q "$tmp/gid-zero.yaml" '.fsGroupChangePolicy')"
[ "$got" = "OnRootMismatch" ] || fail gid-zero "fsGroupChangePolicy is '$got', want OnRootMismatch"
echo "gid-zero: fsGroup is 0, fsGroupChangePolicy kept"
