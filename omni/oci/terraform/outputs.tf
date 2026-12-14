output "public_ip" {
  value = oci_core_instance.node.public_ip
}

output "private_ip" {
  value = oci_core_instance.node.private_ip
}

output "availability_domain" {
  value = local.availability_domain
}

output "image_name" {
  value = oci_core_image.talos.display_name
}

output "tfstate_bucket" {
  value = oci_objectstorage_bucket.tfstate.name
}

output "namespace" {
  value = local.namespace
}

output "host_vault_id" {
  value = oci_kms_vault.host.id
}

output "reserved_public_ip" {
  value = oci_core_public_ip.reserved.ip_address
}
