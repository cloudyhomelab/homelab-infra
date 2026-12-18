stack {
  id          = "ca099087-fe30-42f5-b0dd-b2e7d8e5ab34"
  name        = "20-dns-primary"
  description = "Primary authoritative DNS server"
  tags        = ["aws", "dns", "http", "keycloak", "opnsense", "proxmox", "vm"]
  watch = [
    "/stacks/edge/workloads.yaml",
    "/global-data/ingress-map.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "service_zone", "ingress_zone", "image_index_url", "image_pin"]
  workloads = ["dns-primary"]
}
