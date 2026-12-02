// TERRAMATE: GENERATED AUTOMATICALLY DO NOT EDIT

variable "ca_server_url" {
  sensitive = true
  type      = string
}
variable "ca_sso_realm" {
  sensitive = true
  type      = string
}
variable "ca_sso_token_url" {
  sensitive = true
  type      = string
}
variable "age_secret" {
  sensitive = true
  type      = string
}
variable "vm_username" {
  type = string
}
variable "vm_user_id" {
  type = number
}
data "terraform_remote_state" "proxmox_base" {
  backend = "s3"
  config = merge(local.state_backend, {
    key = "10-proxmox-base.tfstate"
  })
}
data "terraform_remote_state" "vm_addresses" {
  backend = "s3"
  config = merge(local.state_backend, {
    key = "16-vm-addresses.tfstate"
  })
}
locals {
  vm = { for key, workload in local.workload : key => workload if workload.create_vm }
  vm_config = { for key, vm in local.vm : key => merge(local.vm_defaults, { for field, value in vm : field => value if !contains([
    "image",
    "image_version",
    "network",
    "create_vm",
    ], field) }, {
    bridge = data.terraform_remote_state.proxmox_base.outputs.bridges[vm.network]
  }, local.vm_address[key]) }
  vm_defaults = {
    username     = var.vm_username
    user_id      = var.vm_user_id
    timezone     = var.timezone
    searchdomain = var.dns_zone
    reverse_zone = var.reverse_zone
  }
  workload = { for key in local.workload_keys : key => merge(local.workloads.defaults, {
    name = key
  }, local.workloads.workloads[key]) }
  workload_keys = [
    "mgmt-ctl",
    "lab-ctl",
    "iot-ctl",
    "edge-ctl",
  ]
  workloads = yamldecode(file("${path.module}/../workloads.yaml"))
}
locals {
  vm_address = { for key, vm in local.vm : key => {
    create_dns_record = vm.dhcp && try(vm.create_dns_record, true)
    ip4_address_cidr  = vm.dhcp ? null : data.terraform_remote_state.vm_addresses.outputs.addresses[key].ip4_address_cidr
    gateway           = vm.dhcp ? null : data.terraform_remote_state.vm_addresses.outputs.addresses[key].gateway
    dns_addresses = vm.dhcp ? [
    ] : data.terraform_remote_state.vm_addresses.outputs.addresses[key].dns_addresses
  } }
}
module "image_index" {
  for_each       = local.vm_config
  image          = local.workloads.workloads[each.key].image
  image_version  = local.workloads.workloads[each.key].image_version
  index_base_url = local.image_index_url
  source         = "git::https://github.com/cloudyhomelab/terraform-homelab-modules.git//cloudyhome-image-index?ref=main"
}
resource "aws_s3_object" "image_pin" {
  bucket = local.image_pin.bucket
  content = jsonencode({
    image         = local.workloads.workloads[each.key].image
    image_version = each.value.image_version
    image_url     = each.value.download.download_url
  })
  content_type = "application/json"
  for_each     = module.image_index
  key          = "${local.image_pin.prefix}/${local.image_pin.domain}/${each.key}.json"
}
module "image" {
  config   = each.value.download
  for_each = module.image_index
  source   = "git::https://github.com/cloudyhomelab/terraform-homelab-modules.git//cloudyhome-proxmox-image?ref=main"
}
