#!/usr/bin/env bash
# Apply a stack's reviewed tfplan only if a fresh plan still makes the same changes.
# Usage: scripts/apply-plan.sh <stack-dir> [plan args ...]   (the plan args the tfplan was made with)
#
# Plan files differ byte-wise on every run (timestamps, encryption nonces), so the two plans are
# compared on their planned resource and output changes from `tofu show -json`.
set -euo pipefail

PLAN_FILE=tfplan
CHECK_FILE=tfplan.check

die() { echo "error: $*" >&2; exit 1; }

[[ $# -ge 1 ]] || die "usage: $0 <stack-dir> [plan args ...]"
dir="$1"
shift

[[ -f "$dir/$PLAN_FILE" ]] || die "no $PLAN_FILE in $dir; run plan first"

trap 'rm -f "$dir/$CHECK_FILE"' EXIT
tofu -chdir="$dir" plan -input=false -out="$CHECK_FILE" "$@" >/dev/null

planned_changes() {
  local json
  json="$(tofu -chdir="$dir" show -json "$1")"
  jq -S '{resource_changes, output_changes}' <<<"$json"
}

reviewed="$(planned_changes "$PLAN_FILE")"
current="$(planned_changes "$CHECK_FILE")"
[[ "$reviewed" == "$current" ]] \
  || die "stale plan in $dir: a fresh plan makes different changes; plan again and review"

tofu -chdir="$dir" apply -input=false "$PLAN_FILE"
