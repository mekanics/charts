#!/usr/bin/env bash
# Checks that every chart passes env values of false, 0 and '' to its containers.
# `if .value` treats them as unset and drops the variable without an error.
# Needs helm and yq v4.
set -euo pipefail

cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/env.yaml" <<'YAML'
env:
  - { name: CHECK_TEXT, value: text }
  - { name: CHECK_FALSE, value: false }
  - { name: CHECK_ZERO, value: 0 }
  - { name: CHECK_EMPTY, value: '' }
YAML
expected='CHECK_TEXT="text" CHECK_FALSE="false" CHECK_ZERO="0" CHECK_EMPTY=""'

failed=0
for source in charts/*; do
  name="$(basename "$source")"
  chart="$tmp/$name"
  mkdir "$chart"
  # Subcharts are only downloaded for changed charts, and helm refuses to render
  # without them. They do not affect the chart's own env.
  cp -R "$source/templates" "$source/values.yaml" "$chart/"
  yq 'del(.dependencies)' "$source/Chart.yaml" >"$chart/Chart.yaml"

  # The CI values switch on optional parts, such as fava's CronJob.
  args=(-f "$tmp/env.yaml")
  for values in "$source"/ci/*-values.yaml; do
    if [ -f "$values" ]; then args=(-f "$values" "${args[@]}"); fi
  done

  # One line per container that receives the chart's env.
  found="$(helm template check "$chart" "${args[@]}" |
    yq -N '.. | select(tag == "!!map" and has("env")) | .env
      | select(tag == "!!seq") | map(select(.name == "CHECK_*"))
      | select(length > 0)
      | map(.name + "=\"" + .value + "\"") | join(" ")')"

  if [ -z "$found" ]; then
    echo "$name: no container receives env" >&2
    failed=1
    continue
  fi
  while IFS= read -r line; do
    if [ "$line" = "$expected" ]; then
      echo "$name: ok"
    else
      echo "$name: expected $expected" >&2
      echo "$name: rendered $line" >&2
      failed=1
    fi
  done <<<"$found"
done
exit "$failed"
