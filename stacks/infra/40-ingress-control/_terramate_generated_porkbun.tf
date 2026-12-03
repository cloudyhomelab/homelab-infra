// TERRAMATE: GENERATED AUTOMATICALLY DO NOT EDIT

variable "public_domain" {
  description = "Porkbun-registered domain the public records live in."
  nullable    = false
  type        = string
}
variable "porkbun_api_key" {
  ephemeral = true
  sensitive = true
  type      = string
}
variable "porkbun_secret_api_key" {
  ephemeral = true
  sensitive = true
  type      = string
}
provider "porkbun" {
  api_key        = var.porkbun_api_key
  secret_api_key = var.porkbun_secret_api_key
}
