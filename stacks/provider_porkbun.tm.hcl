globals {
  public_domain = "cloudyhome.net"
}

generate_hcl "_terramate_generated_porkbun.tf" {
  condition = tm_contains(terramate.stack.tags, "porkbun")

  content {
    variable "public_domain" {
      description = "Porkbun-registered domain the public records live in."
      type        = string
      nullable    = false
    }

    variable "porkbun_api_key" {
      type      = string
      sensitive = true
      ephemeral = true
    }

    variable "porkbun_secret_api_key" {
      type      = string
      sensitive = true
      ephemeral = true
    }

    provider "porkbun" {
      api_key        = var.porkbun_api_key
      secret_api_key = var.porkbun_secret_api_key
    }
  }
}

generate_hcl "_terramate_generated_porkbun.auto.tfvars" {
  condition = tm_contains(terramate.stack.tags, "porkbun")

  content {
    public_domain = global.public_domain
  }
}
