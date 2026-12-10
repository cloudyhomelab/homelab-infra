#!/usr/bin/env bash
# Init a stack and plan it into its plan file.
#   full:    init and plan output as tofu prints it
#   summary: only the changes, as plan-summary.jq formats them; init and plan output only on failure
# Usage: [PLAN_DIR=<dir>] scripts/plan-stack.sh <stack-dir> <full|summary> [plan args ...]
#   The plan goes to <PLAN_DIR>/<domain>/<stack>/tfplan, or <stack-dir>/tfplan when PLAN_DIR is empty
#   With SUMMARY_FILE set, the summary is also appended to it, whatever the output
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Set once by main
dir=""
stack=""
log=""

die() { echo "error: $*" >&2; exit 1; }

cleanup() { rm -f "$log"; }

# Runs tofu in the stack; its output is shown only on failure
tofu_quiet() {
  if ! tofu -chdir="$dir" "$@" >"$log" 2>&1; then
    cat "$log" >&2
    die "$1 failed in $stack"
  fi
}

# Absolute, so tofu -chdir and the shell's own file tests agree on it
plan_file() {
  if [[ -n "${PLAN_DIR:-}" ]]; then
    echo "$PLAN_DIR/$stack/tfplan"
  else
    echo "$(realpath "$dir")/tfplan"
  fi
}

summarize() {
  local json
  json="$(tofu -chdir="$dir" show -json "$1")"
  jq -r --arg stack "$stack" -f "$REPO_DIR/scripts/plan-summary.jq" <<<"$json"
}

plan_full() {
  local plan="$1"
  shift
  tofu -chdir="$dir" init
  tofu -chdir="$dir" plan -out="$plan" "$@"
  if [[ -n "${SUMMARY_FILE:-}" ]]; then
    summarize "$plan" >>"$SUMMARY_FILE"
  fi
}

plan_summary() {
  local plan="$1" summary
  shift
  tofu_quiet init -input=false
  tofu_quiet plan -input=false -out="$plan" "$@"
  summary="$(summarize "$plan")"
  echo "$summary"
  if [[ -n "${SUMMARY_FILE:-}" ]]; then
    echo "$summary" >>"$SUMMARY_FILE"
  fi
}

main() {
  local output plan
  [[ $# -ge 2 ]] || die "usage: $0 <stack-dir> <full|summary> [plan args ...]"
  dir="$1"
  output="$2"
  shift 2
  # As `just` names stacks, also when terramate runs this with "." from inside the stack
  stack="$(realpath --relative-to="$REPO_DIR/stacks" "$dir")"
  log="$(mktemp)"
  trap cleanup EXIT

  plan="$(plan_file)"
  mkdir -p "$(dirname "$plan")"
  case "$output" in
    full) plan_full "$plan" "$@" ;;
    summary) plan_summary "$plan" "$@" ;;
    *) die "output is full or summary, not: $output" ;;
  esac
}

main "$@"
