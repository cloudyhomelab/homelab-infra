locals {
  workloads = yamldecode(file("${path.module}/../workloads.yaml"))

  vm_defaults = {
    username     = var.vm_username
    user_id      = var.vm_user_id
    timezone     = var.timezone
    searchdomain = var.dns_zone
  }

  # Keys of ../workloads.yaml created here => module config
  vm_config = {
    for key in ["dns-primary"] : key => merge(
      local.vm_defaults,
      local.workloads.defaults,
      { name = key },
      { for field, value in local.workloads.workloads[key] : field => value if !contains(["image", "image_version", "network", "create_vm"], field) },
      { bridge = data.terraform_remote_state.proxmox_base.outputs.bridges[local.workloads.workloads[key].network] },
    )
    if merge(local.workloads.defaults, local.workloads.workloads[key]).create_vm
  }

  forward_zones = toset([trimsuffix(var.dns_zone, "."), trimsuffix(var.reverse_zone, ".")])
}

data "terraform_remote_state" "proxmox_base" {
  backend = "s3"
  config  = merge(local.state_backend, { key = "10-proxmox-base.tfstate" })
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

module "vm" {
  source   = "git::https://github.com/cloudyhomelab/terraform-homelab-modules.git//cloudyhome-proxmox-vm?ref=main"
  for_each = local.vm_config

  image = {
    file_name    = module.image[each.key].file_name
    content_type = module.image[each.key].content_type
    datastore_id = module.image[each.key].datastore_id
  }

  ca_server_url    = var.ca_server_url
  ca_sso_realm     = var.ca_sso_realm
  ca_sso_token_url = var.ca_sso_token_url
  age_secret       = var.age_secret

  config = each.value
}

resource "opnsense_unbound_forward" "this" {
  for_each = length(local.vm_config) > 0 ? local.forward_zones : toset([])

  domain    = each.key
  server_ip = module.vm["dns-primary"].vm_ipv4_address
}
