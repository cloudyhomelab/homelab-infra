stack {
  id          = "7d363149-a87d-4a61-9426-d9188702e20a"
  name        = "18-dns-secondary"
  description = "Secondary authoritative DNS server"
  tags        = ["aws", "dns", "http", "keycloak", "opnsense", "proxmox", "vm"]
  after       = ["/stacks/edge", "/stacks/network"]
  watch = [
    "/stacks/infra/workloads.yaml",
    "/global-data/ingress-map.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "service_zone", "ingress_zone", "image_index_url", "image_pin"]
  workloads = ["ns2"]
}
