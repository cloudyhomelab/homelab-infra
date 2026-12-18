set shell := ["bash", "-euo", "pipefail", "-c"]

# Show this list
default:
    @just --list

# List all domains
domains:
    @find stacks -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort

# List stacks in apply order, optionally of one domain
stacks domain="":
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ -z "{{ domain }}" ]]; then
      terramate -C stacks list --run-order
    else
      [[ -d "stacks/{{ domain }}" ]] || { echo "not a domain: {{ domain }}" >&2; exit 1; }
      terramate -C "stacks/{{ domain }}" list --run-order | sed "s|^|{{ domain }}/|"
    fi

# Run tofu in a stack with its secrets loaded
tofu stack +args:
    #!/usr/bin/env bash
    set -euo pipefail
    dir="stacks/{{ stack }}"
    domain="{{ stack }}"
    domain="${domain%%/*}"
    compgen -G "$dir/*.tf" >/dev/null || { echo "not a stack: {{ stack }} (see: just stacks)" >&2; exit 1; }
    source scripts/load-secrets.sh "$domain"
    exec tofu -chdir="$dir" {{ args }}

# Init one stack
init stack *args:
    just tofu {{ stack }} init {{ args }}

# Plan one stack into tfplan
plan stack *args:
    just tofu {{ stack }} plan -out=tfplan {{ args }}

# Apply one stack's tfplan if a fresh plan still matches
apply stack *args:
    #!/usr/bin/env bash
    set -euo pipefail
    domain="{{ stack }}"
    domain="${domain%%/*}"
    compgen -G "stacks/{{ stack }}/*.tf" >/dev/null || { echo "not a stack: {{ stack }} (see: just stacks)" >&2; exit 1; }
    source scripts/load-secrets.sh "$domain"
    # Ignore a PLAN_DIR left in the shell
    PLAN_DIR= exec scripts/apply-plan.sh "stacks/{{ stack }}" {{ args }}

# Destroy one stack; its state object stays
destroy stack *args:
    just tofu {{ stack }} destroy {{ args }}

# Rename a stack, copying its state; the old state object stays
mv-stack stack name:
    #!/usr/bin/env bash
    set -euo pipefail
    domain="{{ stack }}"
    domain="${domain%%/*}"
    old="{{ stack }}"
    old="${old#*/}"
    [[ "{{ name }}" != */* ]] || { echo "new name is a directory inside the domain, not a path: {{ name }}" >&2; exit 1; }
    # Safe to splice into sed
    [[ "$old" =~ ^[A-Za-z0-9._-]+$ && "{{ name }}" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "stack names may only contain letters, digits, '.', '_' and '-'" >&2; exit 1; }
    compgen -G "stacks/{{ stack }}/*.tf" >/dev/null || { echo "not a stack: {{ stack }} (see: just stacks)" >&2; exit 1; }
    [[ ! -e "stacks/$domain/{{ name }}" ]] || { echo "already exists: $domain/{{ name }}" >&2; exit 1; }
    # Other stacks reference state keys and paths
    refs="$( {
      grep -rnF --exclude-dir=.terraform -e "$old.tfstate" "stacks/$domain" || true
      grep -rnF --exclude-dir=.terraform -e "/$old" stacks scripts justfile || true
    } | grep -v "^stacks/{{ stack }}/" | sort -u || true )"
    if [[ -n "$refs" ]]; then
      echo "still referenced elsewhere, update these first:" >&2
      echo "$refs" >&2
      exit 1
    fi
    # -migrate-state copies from the old key
    just tofu {{ stack }} init -input=false
    # Before the mv so a failure leaves the stack in place
    sed -i -E "/^stack[[:space:]]*\{/,/^\}/ s|^([[:space:]]*name[[:space:]]*=[[:space:]]*)\"${old//./\\.}\"|\1\"{{ name }}\"|" "stacks/{{ stack }}/stack.tm.hcl"
    mv "stacks/{{ stack }}" "stacks/$domain/{{ name }}"
    just tofu "$domain/{{ name }}" init -migrate-state
    just tofu "$domain/{{ name }}" plan -detailed-exitcode

# terramate run in a domain with its secrets loaded
[private]
domain-run domain +args:
    #!/usr/bin/env bash
    set -euo pipefail
    [[ -d "stacks/{{ domain }}" ]] || { echo "not a domain: {{ domain }}" >&2; exit 1; }
    source scripts/load-secrets.sh "{{ domain }}"
    exec terramate -C "stacks/{{ domain }}" run {{ args }}

# terramate run in one domain, or each domain in turn
[private]
domain-or-all-run domain +args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ -n "{{ domain }}" ]]; then
      exec just domain-run "{{ domain }}" {{ args }}
    fi
    # Each domain loads only its own secrets
    for d in $(just domains); do
      just domain-run "$d" {{ args }}
    done

# Init a domain, or all
init-domain domain="":
    just domain-or-all-run "{{ domain }}" --disable-safeguards=git -- tofu init

# Reconfigure a domain's backends, or all
reconfigure-domain domain="":
    just domain-or-all-run "{{ domain }}" --disable-safeguards=git -- tofu init -reconfigure

# Upgrade a domain's modules and providers, or all
upgrade-domain domain="":
    just domain-or-all-run "{{ domain }}" --disable-safeguards=git -- tofu init -upgrade

# plan_dir must be empty or absolute outside the repo
[private]
check-plan-dir plan_dir:
    #!/usr/bin/env bash
    set -euo pipefail
    [[ -n "{{ plan_dir }}" ]] || exit 0
    [[ "{{ plan_dir }}" == /* ]] || { echo "plan_dir must be an absolute path: {{ plan_dir }}" >&2; exit 1; }
    plan_dir="$(realpath -m "{{ plan_dir }}")"
    [[ "$plan_dir/" != "{{ justfile_directory() }}/"* ]] || { echo "plan_dir must be outside the repository: {{ plan_dir }}" >&2; exit 1; }

# Plan a domain in order into tfplan or <plan_dir>/<domain>/<stack>/tfplan, summary in <plan_dir>/plan-summary.txt; skips manual stacks
plan-domain domain output="full" plan_dir="":
    #!/usr/bin/env bash
    set -euo pipefail
    just check-plan-dir "{{ plan_dir }}"
    case "{{ output }}" in
      full) quiet=() ;;
      summary) quiet=(--quiet) ;;
      *) echo "output is full or summary, not: {{ output }}" >&2; exit 1 ;;
    esac
    summary_file=""
    if [[ -n "{{ plan_dir }}" ]]; then
      summary_file="{{ plan_dir }}/plan-summary.txt"
      mkdir -p "{{ plan_dir }}"
      printf '' >"$summary_file"
    fi
    PLAN_DIR="{{ plan_dir }}" SUMMARY_FILE="$summary_file" exec just domain-run "{{ domain }}" "${quiet[@]}" --disable-safeguards=git --no-tags manual -- "{{ justfile_directory() }}/scripts/plan-stack.sh" . "{{ output }}"

# Apply a domain's plans in order, stopping at the first stale one; skips manual stacks
apply-domain domain plan_dir="":
    just check-plan-dir "{{ plan_dir }}"
    PLAN_DIR="{{ plan_dir }}" just domain-run {{ domain }} --no-tags manual -- "{{ justfile_directory() }}/scripts/apply-plan.sh" .

# Copy a domain's S3 key into its secrets; creates its state passphrase once
s3-key domain:
    #!/usr/bin/env bash
    set -euo pipefail
    [[ -d "stacks/{{ domain }}" ]] || { echo "not a domain: {{ domain }}" >&2; exit 1; }
    # storage uses the S3 admin credentials
    [[ "{{ domain }}" != storage ]] || { echo "storage uses the S3 admin credentials; set them with: just secrets storage" >&2; exit 1; }
    secrets="secrets/{{ domain }}.sops.yaml"
    passphrase_bytes=32
    keys="$(just tofu storage/10-s3-access output -json s3_keys)"
    jq -e --arg d "{{ domain }}" 'has($d)' <<<"$keys" >/dev/null \
      || { echo "no S3 key for {{ domain }}; add it to stacks/storage/s3-access.yaml and apply storage/10-s3-access" >&2; exit 1; }
    if [[ ! -f "$secrets" ]]; then
      empty="$(mktemp --suffix=.yaml)"
      echo '{}' >"$empty"
      sops encrypt --filename-override "$secrets" "$empty" >"$secrets"
      rm -f "$empty"
    fi
    jq --arg d "{{ domain }}" '.[$d].access_key' <<<"$keys" | sops set --idempotent --value-stdin "$secrets" '["AWS_ACCESS_KEY_ID"]'
    jq --arg d "{{ domain }}" '.[$d].secret_key' <<<"$keys" | sops set --idempotent --value-stdin "$secrets" '["AWS_SECRET_ACCESS_KEY"]'
    # A new passphrase makes existing state unreadable
    if ! sops decrypt --extract '["TF_VAR_state_passphrase"]' "$secrets" >/dev/null 2>&1; then
      openssl rand -base64 "$passphrase_bytes" | jq -R . | sops set --value-stdin "$secrets" '["TF_VAR_state_passphrase"]'
      echo "created TF_VAR_state_passphrase in $secrets"
    fi
    echo "S3 key of {{ domain }} written to $secrets"

# Edit a domain's secrets file
secrets domain:
    mkdir -p secrets
    sops secrets/{{ domain }}.sops.yaml

# Format all OpenTofu files
fmt:
    tofu fmt -recursive

# Run pre-commit on all files
lint:
    pre-commit run --all-files

# Check the data files against each other
validate:
    @uv run --locked --quiet --project scripts scripts/check-ingress-map.py

# Pin workloads to their newest image, or all
update-images *workloads:
    scripts/update-image-pins.sh {{ workloads }}
