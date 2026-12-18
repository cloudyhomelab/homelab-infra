# Wiring shared by every stack tagged vm: its workloads resolved to module configs, their pinned images
# downloaded and recorded. The stack's main.tf holds the cloudyhome-proxmox-vm call.

globals {
  # Keys of the domain's workloads.yaml that the stack creates
  workloads = []

  # Stack whose state holds the addresses of the domain's static VMs; null where workloads.yaml carries them
  vm_addresses_stack = null
}

assert {
  assertion = tm_contains(terramate.stack.tags, "vm") == (tm_length(global.workloads) > 0)
  message   = "the vm tag and a non-empty workloads global go together"
}

assert {
  assertion = !tm_contains(terramate.stack.tags, "vm") || (
    tm_contains(terramate.stack.tags, "dns") &&
    tm_length(tm_setsubtract(["dns_zone", "service_zone", "ingress_zone"], global.uses)) == 0
  )
  message = "a vm stack records its services' CNAMEs: it needs the dns tag and dns_zone, service_zone and ingress_zone in uses"
}

generate_hcl "_terramate_generated_vm.tf" {
  condition = tm_contains(terramate.stack.tags, "vm")

  lets {
    addresses_from_state = global.vm_addresses_stack != null
  }

  content {
    # Module inputs from secrets/global.sops.yaml. Not ephemeral: the module writes them into
    # cloud-init, so they end up in (encrypted) state.
    variable "ca_server_url" {
      type      = string
      sensitive = true
    }

    variable "ca_sso_realm" {
      type      = string
      sensitive = true
    }

    variable "ca_sso_token_url" {
      type      = string
      sensitive = true
    }

    variable "age_secret" {
      type      = string
      sensitive = true
    }

    variable "vm_username" {
      type = string
    }

    variable "vm_user_id" {
      type = number
    }

    data "terraform_remote_state" "proxmox_base" {
      backend = "s3"
      config  = merge(local.state_backend, { key = "10-proxmox-base.tfstate" })
    }

    tm_dynamic "data" {
      labels    = ["terraform_remote_state", "vm_addresses"]
      condition = let.addresses_from_state
      content {
        backend = "s3"
        config  = merge(local.state_backend, { key = "${global.vm_addresses_stack}.tfstate" })
      }
    }

    locals {
      workloads     = yamldecode(file("${path.module}/../workloads.yaml"))
      workload_keys = global.workloads

      workload = { for key in local.workload_keys : key => merge(local.workloads.defaults, { name = key }, local.workloads.workloads[key]) }
      vm       = { for key, workload in local.workload : key => workload if workload.create_vm }

      vm_defaults = {
        username     = var.vm_username
        user_id      = var.vm_user_id
        timezone     = var.timezone
        searchdomain = var.dns_zone
        reverse_zone = var.reverse_zone
      }

      vm_config = {
        for key, vm in local.vm : key => merge(
          local.vm_defaults,
          { for field, value in vm : field => value if !contains(["image", "image_version", "network", "create_vm", "own_ingress"], field) },
          { bridge = data.terraform_remote_state.proxmox_base.outputs.bridges[vm.network] },
          local.vm_address[key],
        )
      }
    }

    tm_dynamic "locals" {
      condition = let.addresses_from_state
      content {
        # The addresses stack records static VMs in DNS; the module records only DHCP ones
        vm_address = {
          for key, vm in local.vm : key => {
            create_dns_record = vm.dhcp && try(vm.create_dns_record, true)
            ip4_address_cidr  = vm.dhcp ? null : data.terraform_remote_state.vm_addresses.outputs.addresses[key].ip4_address_cidr
            gateway           = vm.dhcp ? null : data.terraform_remote_state.vm_addresses.outputs.addresses[key].gateway
            dns_addresses     = vm.dhcp ? [] : data.terraform_remote_state.vm_addresses.outputs.addresses[key].dns_addresses
          }
        }
      }
    }

    tm_dynamic "locals" {
      condition = !let.addresses_from_state
      content {
        vm_address = { for key in local.workload_keys : key => {} }
      }
    }

    module "image_index" {
      source   = "git::https://github.com/cloudyhomelab/terraform-homelab-modules.git//cloudyhome-image-index?ref=main"
      for_each = local.vm_config

      index_base_url = local.image_index_url
      image          = local.workloads.workloads[each.key].image
      image_version  = local.workloads.workloads[each.key].image_version
    }

    resource "aws_s3_object" "image_pin" {
      for_each = module.image_index

      bucket       = local.image_pin.bucket
      key          = "${local.image_pin.prefix}/${local.image_pin.domain}/${each.key}.json"
      content_type = "application/json"
      content = jsonencode({
        image         = local.workloads.workloads[each.key].image
        image_version = each.value.image_version
        image_url     = each.value.download.download_url
      })
    }

    module "image" {
      source   = "git::https://github.com/cloudyhomelab/terraform-homelab-modules.git//cloudyhome-proxmox-image?ref=main"
      for_each = module.image_index

      config = each.value.download
    }

    locals {
      ingress_map = yamldecode(file("${path.module}/../../../global-data/ingress-map.yaml"))

      # Matches the TTL the VM module gives its own records
      service_ttl = 300

      # Grouped so a name listed twice fails a precondition instead of the map
      service = {
        for entry in flatten([
          for key, vm in local.vm : [
            for service in module.image_index[key].services : {
              name       = service
              vm         = vm.name
              network    = vm.network
              dns_record = try(vm.create_dns_record, true)
              ingress    = vm.own_ingress ? vm.name : try(local.ingress_map[vm.network], "")
            }
          ]
        ]) : entry.name => entry...
      }
    }

    resource "dns_cname_record" "service_vm" {
      for_each = local.service

      zone  = "${trimsuffix(var.service_zone, ".")}."
      name  = each.key
      cname = "${each.value[0].vm}.${trimsuffix(var.dns_zone, ".")}."
      ttl   = local.service_ttl

      lifecycle {
        precondition {
          condition     = length(each.value) == 1
          error_message = "Service ${each.key} is listed ${length(each.value)} times, by ${join(", ", each.value[*].vm)}."
        }

        precondition {
          condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", each.key))
          error_message = "Service ${each.key} of ${each.value[0].vm} is not a lowercase DNS label."
        }

        precondition {
          condition     = each.value[0].dns_record
          error_message = "${each.value[0].vm} lists services but has create_dns_record off, so ${each.value[0].vm}.${var.dns_zone} does not exist."
        }
      }
    }

    resource "dns_cname_record" "service_tls" {
      for_each = local.service

      zone  = "${trimsuffix(var.ingress_zone, ".")}."
      name  = each.key
      cname = "${each.value[0].ingress}.${trimsuffix(var.dns_zone, ".")}."
      ttl   = local.service_ttl

      lifecycle {
        precondition {
          condition     = each.value[0].ingress != ""
          error_message = "${each.value[0].vm} lists services, but ${each.value[0].network} has no ingress controller in global-data/ingress-map.yaml and own_ingress is false."
        }
      }
    }
  }
}
