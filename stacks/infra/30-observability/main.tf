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
