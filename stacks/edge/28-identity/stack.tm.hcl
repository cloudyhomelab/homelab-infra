stack {
  id          = "3c853271-02fe-4837-b1d8-a41901753ada"
  name        = "28-identity"
  description = "Identity server"
  tags        = ["aws", "dns", "http", "keycloak", "proxmox", "vm"]
  watch = [
    "/stacks/edge/workloads.yaml",
    "/global-data/ingress-map.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "service_zone", "ingress_zone", "image_index_url", "image_pin"]
  workloads = ["identity"]
}
