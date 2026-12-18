stack {
  id          = "0dbb005c-0c56-4d41-a38e-04f13a06bc60"
  name        = "30-netbox"
  description = "NetBox, the IPAM source of truth"
  tags        = ["aws", "dns", "http", "keycloak", "proxmox", "vm"]
  watch = [
    "/stacks/edge/workloads.yaml",
    "/global-data/ingress-map.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "service_zone", "ingress_zone", "image_index_url", "image_pin"]
  workloads = ["netbox"]
}
