locals {
  workloads = yamldecode(file("${path.module}/../workloads.yaml"))
  workload  = { for key, settings in local.workloads.workloads : key => merge(local.workloads.defaults, settings) }

  addresses = data.terraform_remote_state.vm_addresses.outputs.addresses

  # The VM stacks each see only their own VMs' services; a name taken twice in the domain shows up here
  service_vms = {
    for entry in flatten([
      for key, workload in local.workload : [for service in module.image_index[key].services : { service = service, vm = key }] if workload.create_vm
    ]) : entry.service => entry.vm...
  }

  dhcp_with_storage = sort([for key, workload in local.workload : key if workload.create_vm && workload.dhcp && length(module.image_index[key].storage) > 0])
}

data "terraform_remote_state" "vm_addresses" {
  backend = "s3"
  config  = merge(local.state_backend, { key = "16-vm-addresses.tfstate" })
}

module "image_index" {
  source   = "git::https://github.com/cloudyhomelab/terraform-homelab-modules.git//cloudyhome-image-index?ref=main"
  for_each = local.workload

  index_base_url = local.image_index_url
  image          = local.workloads.workloads[each.key].image
  image_version  = local.workloads.workloads[each.key].image_version
}

module "storage" {
  source = "git::https://github.com/cloudyhomelab/terraform-homelab-modules.git//cloudyhome-truenas-app-storage?ref=main"

  root = var.truenas_app_data_root

  clients = {
    for key, workload in local.workload : key => {
      storage = module.image_index[key].storage
      address = workload.create_vm && !workload.dhcp ? split("/", local.addresses[key].ip4_address_cidr)[0] : null
    }
  }
}

output "shares" {
  description = "<app>/<dataset> => dataset name, share path and allowed hosts."
  value       = module.storage.shares

  precondition {
    condition     = length(local.dhcp_with_storage) == 0
    error_message = "VMs ${join(", ", local.dhcp_with_storage)} use DHCP but their images need storage; shares allow hosts by static address only."
  }
}

output "services" {
  description = "Service name => workload whose VM runs it."
  value       = { for service, vms in local.service_vms : service => one(vms) }

  precondition {
    condition     = alltrue([for vms in values(local.service_vms) : length(vms) == 1])
    error_message = "Services listed by more than one VM: ${join("; ", [for service, vms in local.service_vms : "${service} (${join(", ", vms)})" if length(vms) > 1])}."
  }
}
