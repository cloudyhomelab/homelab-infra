stack {
  id          = "923f67ad-8627-4c5c-b735-71a8c1f11156"
  name        = "60-homeassistant"
  description = "Home Assistant server"
  tags        = ["aws", "dns", "http", "keycloak", "proxmox", "vm"]
  after       = ["/stacks/edge", "/stacks/network"]
  watch = [
    "/stacks/infra/workloads.yaml",
    "/global-data/ingress-map.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "service_zone", "ingress_zone", "image_index_url", "image_pin"]
  workloads = ["homeassistant"]
}
