stack {
  id          = "05c2f203-7837-4de5-ad39-06e991c4c17d"
  name        = "19-dns-resolver"
  description = "DNS resolver"
  tags        = ["aws", "dns", "http", "keycloak", "proxmox", "vm"]
  after       = ["/stacks/edge", "/stacks/network"]
  watch = [
    "/stacks/infra/workloads.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "image_index_url", "image_pin"]
  workloads = ["resolver2"]
}
