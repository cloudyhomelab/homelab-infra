stack {
  id          = "cdad65fe-1c95-43af-bf80-475f3da65cb7"
  name        = "40-ingress-control"
  description = "Ingress controllers, one per network"
  tags        = ["aws", "dns", "http", "keycloak", "porkbun", "proxmox", "vm"]
  after       = ["/stacks/edge", "/stacks/network"]
  watch = [
    "/stacks/infra/workloads.yaml",
    "/global-data/ingress-map.yaml",
  ]
}

globals {
  uses      = ["timezone", "dns_zone", "reverse_zone", "service_zone", "ingress_zone", "image_index_url", "image_pin"]
  workloads = ["mgmt-ctl", "lab-ctl", "iot-ctl", "edge-ctl"]
}
