# Where two planned-change documents (as apply-plan.sh builds them) differ: one line per
# differing attribute, "<address>: <attribute path>". Values stay out: apply logs may be public.
# Usage: jq -rn --argjson reviewed <json> --argjson fresh <json> -f scripts/plan-diff.jq

# Each changed resource and output by name, mapped to its change
def by_name:
  (.resource_changes | map({key: .address, value: .change}) | from_entries)
  + (.output_changes | with_entries(.key = "output \(.key)"));

# [ "before", "ipv4_addresses", 1, 0 ] -> "before.ipv4_addresses[1][0]"
def path_text:
  map(if type == "number" then "[\(.)]" else ".\(.)" end) | join("") | ltrimstr(".");

# Every attribute as {"<path>": value}; an empty object or array counts as a value
def leaf_values:
  [paths(if type == "object" or type == "array" then length == 0 else true end) as $p
   | {key: ($p | path_text), value: getpath($p)}]
  | from_entries;

def differing_paths($old; $new):
  ($old | leaf_values) as $o
  | ($new | leaf_values) as $n
  | ($o + $n | keys[])
  | select(. as $k | $o[$k] != $n[$k] or ($o | has($k)) != ($n | has($k)));

($reviewed | by_name) as $r
| ($fresh | by_name) as $f
| ($r + $f | keys[]) as $name
| if ($f | has($name) | not) then "\($name): only in the reviewed plan"
  elif ($r | has($name) | not) then "\($name): only in the fresh plan"
  else differing_paths($r[$name]; $f[$name]) | "\($name): \(.)"
  end
