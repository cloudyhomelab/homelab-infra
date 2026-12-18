# homelab-infra

## Adding a stack

A stack is a directory under `stacks/<domain>/`. Terramate generates the backend, provider and shared-variable wiring from the stack's tags and `uses` global. The stack's own resources are hand-written.

### 1. Create

```sh
terramate create stacks/<domain>/40-foo \
  --description "What it manages" \
  --watch /stacks/<domain>/workloads.yaml \
  --no-generate
```

- Writes `stack.tm.hcl` with a fresh UUID `id`; `name` defaults to the directory name.
- `name` must equal the directory name: the state key is `<basename>.tfstate`.
- The number prefix sets the run order inside the domain.
- `infra` stacks also need `--after /stacks/edge,/stacks/network`, so they run after the domains they depend on.
- `--watch` lists files outside the stack that it reads, so changing them marks the stack as changed.
- `--tags` on `create` filters existing stacks; it does not set tags on the new one.

### 2. Set tags and `uses`

Edit `stack.tm.hcl`:

```hcl
stack {
  # ...
  tags = ["dns", "keycloak", "proxmox"]
}

globals {
  uses = ["timezone", "dns_zone", "reverse_zone"]
}
```

- `tags`: each one adds a provider and its wiring.
  - Tags: `proxmox`, `proxmox-root` (only for `00-proxmox-init`), `time`, `http`, `keycloak`, `dns`, `netbox`, `opnsense`, `truenas`, `aws` (S3 only, on the lab's S3 server, with the domain's S3 key), `minio` (S3 admin, only for `storage/10-s3-access`).
  - Provider versions are in `stacks/opentofu.tm.hcl`.
  - `vm` adds no provider: it generates the VM wiring for the keys of `../workloads.yaml` listed in the stack's `workloads` global.
    - Needs the tags `aws`, `dns`, `http`, `keycloak`, `proxmox` and, in `uses`, `timezone`, `dns_zone`, `reverse_zone`, `service_zone`, `ingress_zone`, `image_index_url`, `image_pin`.
    - Needs `--watch /global-data/ingress-map.yaml`.
- `uses`: entries from `shared_entries` in `stacks/shared.tm.hcl`; an unknown name fails an assert.

### 3. Generate

```sh
terramate generate
```

Generated files (`_terramate_generated_*`) are never edited by hand; the `terramate-generate` pre-commit hook fails when they are stale.

| File | Generated when | Contents |
|---|---|---|
| `_terramate_generated_opentofu.tf` | always | `required_providers` for the tags, S3 backend (bucket `tofu-state-<domain>`), state encryption, `local.state_backend`, `var.state_passphrase` |
| `_terramate_generated_shared.tf` | `uses` is non-empty | the listed variables and locals |
| `_terramate_generated_proxmox.tf` and `.auto.tfvars` | `proxmox` tag | provider, endpoint, API token read from the `00-proxmox-init` state |
| `_terramate_generated_<provider>.tf` and `.auto.tfvars` | matching tag | provider block and its variables |
| `_terramate_generated_vm.tf` | `vm` tag | VM module variables, `local.vm` (the stack's workloads with `create_vm`), `local.vm_config` (their module configs), image index, image pin, image download and service CNAMEs |

### 4. Write by hand

- `main.tf`: resources and module calls.
  - Read another stack's outputs with `terraform_remote_state`, `config = merge(local.state_backend, { key = "<stack>.tfstate" })`.
  - For a VM, call `cloudyhome-proxmox-vm` with `for_each = local.vm_config` and `module.image[each.key]`; see an existing VM stack.
  - Each pinned image is also written to `<image_bucket>/<image_pin_prefix>/<domain>/<workload>.json` (`image`, `image_version`, `image_url`); image pruning keeps every build listed there. Needs `image_pins: true` for the domain in `stacks/storage/s3-access.yaml`.
  - Static VM addresses come from the state of the domain's `vm_addresses_stack` global (`stacks/<domain>/domain.tm.hcl`); without it, from `workloads.yaml`.
  - Each service in the image's `SERVICES` gets two CNAMEs:
    - `<service>.<service_zone>` -> `<vm>.<dns_zone>`
    - `<service>.<ingress_zone>` -> `<controller>.<dns_zone>`: the VM's VLAN's controller in `global-data/ingress-map.yaml`, or the VM itself with `own_ingress: true`
    - The plan fails when a service name is not a lowercase DNS label, is listed by two VMs of the domain (checked in `17-storage`), the VM has `create_dns_record: false`, or its VLAN has no controller and `own_ingress` is false.
- `variables.tf`: only variables no generated file declares.
- `outputs.tf`, `locals.tf` as needed.
- Data files:
  - A new workload gets an entry in `stacks/<domain>/workloads.yaml`.
  - A new address goes in `global-data/ipam.yaml` if needed.
- Secrets: `just secrets <domain>`, keyed `TF_VAR_<variable>`; `scripts/load-secrets.sh` exports them.

### 5. Lock and check

```sh
just init <domain>/40-foo     # writes .terraform.lock.hcl, which is committed
just plan <domain>/40-foo
just stacks <domain>          # confirms the place in the run order
just lint
```

## S3 access

`stacks/storage/10-s3-access` owns every state bucket `tofu-state-<domain>` (versioned) and, per domain, the S3 user `tofu-<domain>` with a policy for its own bucket and, with `image_pins`, its image pins. It authenticates with the S3 admin credentials; every other domain only gets its own key.

### Give a domain its key

1. Add the domain to `stacks/storage/s3-access.yaml`.
2. Plan, then apply the plan:
   ```sh
   just plan storage/10-s3-access
   just apply storage/10-s3-access
   ```
3. Copy the key into the domain's secrets file; a missing state passphrase is created once:
   ```sh
   just s3-key <domain>
   ```

Rotating a key: `just plan storage/10-s3-access -replace='minio_iam_user.domain["<domain>"]'`, `just apply` with the same arguments, then `just s3-key <domain>`.

### Bootstrap on a new S3 server

The storage domain keeps its state in a bucket it manages itself, so its first apply runs on local state.

1. `just secrets storage` with the admin user and password as both `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` (backend) and `TF_VAR_minio_user` / `TF_VAR_minio_password` (provider), and `TF_VAR_state_passphrase` from `openssl rand -base64 32`.
2. Add `stacks/storage/10-s3-access/backend_override.tf`, never committed:
   ```hcl
   terraform {
     backend "local" {}
   }
   ```
3. Apply on local state:
   ```sh
   just init storage/10-s3-access
   just plan storage/10-s3-access
   just apply storage/10-s3-access
   ```
4. Delete `backend_override.tf`, move the state into the bucket, then delete `terraform.tfstate*` in the stack:
   ```sh
   just init storage/10-s3-access -migrate-state
   ```
5. `just s3-key <domain>` for every domain.
