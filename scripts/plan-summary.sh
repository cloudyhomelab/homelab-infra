#!/usr/bin/env bash
# Plan a stack into its tfplan file and print only the changes it makes, as plan-summary.jq
# formats them. The full plan output is shown only on failure.
# Usage: scripts/plan-summary.sh <stack-dir> [plan args ...]
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLAN_FILE=tfplan

die() { echo "error: $*" >&2; exit 1; }

[[ $# -ge 1 ]] || die "usage: $0 <stack-dir> [plan args ...]"
dir="$1"
shift
# As `just` names stacks, also when terramate runs this with "." from inside the stack
stack="$(realpath --relative-to="$REPO_DIR/stacks" "$dir")"

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
if ! tofu -chdir="$dir" plan -input=false -out="$PLAN_FILE" "$@" >"$log" 2>&1; then
  cat "$log" >&2
  die "plan failed in $stack"
fi

json="$(tofu -chdir="$dir" show -json "$PLAN_FILE")"
jq -r --arg stack "$stack" -f "$REPO_DIR/scripts/plan-summary.jq" <<<"$json"
