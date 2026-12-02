stack {
  id          = "923f67ad-8627-4c5c-b735-71a8c1f11156"
  name        = "60-homeassistant"
  description = "Home Assistant server"
  tags        = ["aws", "dns", "http", "keycloak", "proxmox", "vm"]
  after       = ["/stacks/edge", "/stacks/network"]
  watch = [
    "/stacks/infra/workloads.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "image_index_url", "image_pin"]
  workloads = ["homeassistant"]
}
