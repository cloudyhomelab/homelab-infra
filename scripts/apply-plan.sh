#!/usr/bin/env bash
# Init a stack and apply its reviewed plan file only if a fresh plan still makes the same changes.
# Usage: [PLAN_DIR=<dir>] scripts/apply-plan.sh <stack-dir> [plan args ...]   (the plan args the plan was made with)
#   The plan is read from <PLAN_DIR>/<domain>/<stack>/tfplan, or <stack-dir>/tfplan when PLAN_DIR is empty
#
# Plan files differ byte-wise on every run (timestamps, encryption nonces), so the two plans are
# compared on their planned resource and output changes from `tofu show -json`. No-op entries are
# left out: they carry values that drift between plans on their own, such as a node's clock.
# A replaced VM's guest-reported network attributes are left out too: floating VIPs and interfaces
# created inside the guest change them, and the old VM's values cannot change what is applied.
# The configured MAC is in network_device, which is still compared.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHECK_FILE=tfplan.check

# Set once by main
dir=""
stack=""
plan=""
log=""

die() { echo "error: $*" >&2; exit 1; }

cleanup() { rm -f "$log" "$dir/$CHECK_FILE"; }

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

planned_changes() {
  local json
  json="$(tofu -chdir="$dir" show -json "$1")"
  jq -S '
  def without_guest_network:
    del(.ipv4_addresses, .ipv6_addresses, .mac_addresses, .network_interface_names);
  def without_replaced_vm_network:
    if .type == "proxmox_virtual_environment_vm"
       and (.change.actions | sort) == ["create", "delete"] then
      .change |= (
        (if (.before | type) == "object" then .before |= without_guest_network else . end)
        | if (.before_sensitive | type) == "object" then .before_sensitive |= without_guest_network else . end)
    else . end;
  {
    resource_changes: [.resource_changes[]? | select(.change.actions != ["no-op"])
                       | without_replaced_vm_network],
    output_changes: (.output_changes // {} | with_entries(select(.value.actions != ["no-op"])))
  }' <<<"$json"
}

check_not_stale() {
  local reviewed current
  tofu_quiet plan -input=false -out="$CHECK_FILE" "$@"
  reviewed="$(planned_changes "$plan")"
  current="$(planned_changes "$CHECK_FILE")"
  if [[ "$reviewed" != "$current" ]]; then
    echo "differs between the reviewed and a fresh plan:" >&2
    jq -rn --argjson reviewed "$reviewed" --argjson fresh "$current" \
      -f "$REPO_DIR/scripts/plan-diff.jq" >&2
    die "stale plan in $stack: a fresh plan makes different changes; plan again and review"
  fi
}

main() {
  [[ $# -ge 1 ]] || die "usage: $0 <stack-dir> [plan args ...]"
  dir="$1"
  shift
  # As `just` names stacks, also when terramate runs this with "." from inside the stack
  stack="$(realpath --relative-to="$REPO_DIR/stacks" "$dir")"
  log="$(mktemp)"
  trap cleanup EXIT

  plan="$(plan_file)"
  [[ -f "$plan" ]] || die "no plan file $plan for $stack; run plan first"
  tofu_quiet init -input=false
  check_not_stale "$@"
  tofu -chdir="$dir" apply -input=false "$plan"
}

main "$@"
