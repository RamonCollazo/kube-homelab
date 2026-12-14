terraform {
  required_version = ">= 1.12"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
  }

  backend "local" {}
}

provider "oci" {
  config_file_profile = var.oci_profile
}
