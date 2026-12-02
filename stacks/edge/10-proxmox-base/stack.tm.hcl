stack {
  id          = "f0ca6ccb-dbae-44b9-8a2b-15fe431feec0"
  name        = "10-proxmox-base"
  description = "Prepare the Proxmox environment for deployments"
  tags        = ["proxmox"]
  watch = [
    "/global-data/ipam.yaml",
  ]
}

globals {
  # Orders the nodes' ACME certificates, so it also runs against the self-signed one
  proxmox_insecure = true

  uses = ["timezone", "acme_account_name", "pve_search_domain", "acme_dns", "porkbun_api_key", "porkbun_secret_api_key"]
}
