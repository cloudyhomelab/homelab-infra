stack {
  id          = "585bf157-d0f1-4d54-8b4d-3a05c6a741f8"
  name        = "50-arr-stack"
  description = "Media automation server"
  tags        = ["aws", "dns", "http", "keycloak", "proxmox", "vm"]
  after       = ["/stacks/edge", "/stacks/network"]
  watch = [
    "/stacks/infra/workloads.yaml",
    "/global-data/ingress-map.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "service_zone", "ingress_zone", "image_index_url", "image_pin"]
  workloads = ["arr-stack"]
}
