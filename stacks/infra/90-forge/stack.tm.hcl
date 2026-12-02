stack {
  id          = "f8a0a9c7-750b-46ea-bb07-abd82fe49a52"
  name        = "90-forge"
  description = "Forge server"
  tags        = ["aws", "dns", "http", "keycloak", "proxmox", "vm"]
  after       = ["/stacks/edge", "/stacks/network"]
  watch = [
    "/stacks/infra/workloads.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "image_index_url", "image_pin"]
  workloads = ["forge"]
}
