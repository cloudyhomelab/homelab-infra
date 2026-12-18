locals {
  forward_zones = toset([for zone in [var.dns_zone, var.reverse_zone, var.service_zone, var.ingress_zone] : trimsuffix(zone, ".")])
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
  for_each = length(local.vm) > 0 ? local.forward_zones : toset([])

  domain    = each.key
  server_ip = module.vm["dns-primary"].vm_ipv4_address
}
