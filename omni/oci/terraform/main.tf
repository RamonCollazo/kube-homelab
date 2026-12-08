data "oci_identity_compartments" "this" {
  compartment_id = var.tenancy_ocid
  name           = var.compartment_name
  state          = "ACTIVE"
}

data "oci_identity_availability_domains" "this" {
  compartment_id = var.tenancy_ocid
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

locals {
  compartment_id = one(data.oci_identity_compartments.this.compartments).id
  namespace      = data.oci_objectstorage_namespace.this.namespace
  availability_domain = one([
    for ad in data.oci_identity_availability_domains.this.availability_domains : ad.name
    if endswith(ad.name, var.availability_domain)
  ])
}
