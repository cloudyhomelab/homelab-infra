#!/usr/bin/env bash
# Apply a stack's reviewed tfplan only if a fresh plan still makes the same changes.
# Usage: scripts/apply-plan.sh <stack-dir> [plan args ...]   (the plan args the tfplan was made with)
#
# Plan files differ byte-wise on every run (timestamps, encryption nonces), so the two plans are
# compared on their planned resource and output changes from `tofu show -json`. No-op entries are
# left out: they carry values that drift between plans on their own, such as a node's clock.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLAN_FILE=tfplan
CHECK_FILE=tfplan.check

die() { echo "error: $*" >&2; exit 1; }

[[ $# -ge 1 ]] || die "usage: $0 <stack-dir> [plan args ...]"
dir="$1"
shift
# As `just` names stacks, also when terramate runs this with "." from inside the stack
stack="$(realpath --relative-to="$REPO_DIR/stacks" "$dir")"

[[ -f "$dir/$PLAN_FILE" ]] || die "no $PLAN_FILE in $stack; run plan first"

trap 'rm -f "$dir/$CHECK_FILE"' EXIT
tofu -chdir="$dir" plan -input=false -out="$CHECK_FILE" "$@" >/dev/null

planned_changes() {
  local json
  json="$(tofu -chdir="$dir" show -json "$1")"
  jq -S '{
    resource_changes: [.resource_changes[]? | select(.change.actions != ["no-op"])],
    output_changes: (.output_changes // {} | with_entries(select(.value.actions != ["no-op"])))
  }' <<<"$json"
}

reviewed="$(planned_changes "$PLAN_FILE")"
current="$(planned_changes "$CHECK_FILE")"
[[ "$reviewed" == "$current" ]] \
  || die "stale plan in $stack: a fresh plan makes different changes; plan again and review"

tofu -chdir="$dir" apply -input=false "$PLAN_FILE"
