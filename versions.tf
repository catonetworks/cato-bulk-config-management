terraform {
  required_version = ">= 1.7.0" # import/removed/moved blocks with for_each

  required_providers {
    cato = {
      source  = "catonetworks/cato"
      version = ">= 2.0.1" # 2.0.1 or newer; published to the Terraform Registry, resolved directly, no mirror
    }
  }
}
