# Summarise `tofu show -json <planfile>`: one count line, then one line per changed resource.
# Usage: jq -r --arg stack <name> -f scripts/plan-summary.jq

# An action unknown to this table still prints, under its raw name
def action_label:
  { "create": "(create) +", "update": "(update) ~", "delete": "(delete) -",
    "delete,create": "(replace) -/+", "create,delete": "(replace) +/-",
    "read": "(read) <=", "forget": "(forget) ." }[join(",")] // "(\(join(",")))";

[.resource_changes[]? | select(.change.actions != ["no-op"])] as $changes
| [.output_changes // {} | to_entries[] | select(.value.actions != ["no-op"])] as $outputs
| def count(f): [$changes[] | select(.change.actions | f)] | length;
if ($changes | length) == 0 and ($outputs | length) == 0 then
  "\($stack): no changes"
else
  "\($stack): \(count(. == ["create"])) to add, \(count(. == ["update"])) to change, "
    + "\(count(length == 2)) to replace, \(count(. == ["delete"])) to destroy, "
    + "\($outputs | length) outputs changed",
  ($changes[] | "  \(.change.actions | action_label) \(.address)")
end
